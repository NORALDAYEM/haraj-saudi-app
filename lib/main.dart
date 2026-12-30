import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'core/ui_text.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

import 'auth/phone_auth_pages.dart';
import 'features/auction_live.dart';
import 'features/feature_days.dart';
import 'core/api_client.dart';
import 'core/app_messages.dart';
import 'core/app_sounds.dart';
import 'core/countries.dart';
import 'core/custom_content.dart';
import 'core/device_info.dart';
import 'core/live_tracker.dart';
import 'features/business/debts_page.dart';
import 'features/business/finance_page.dart';
import 'features/business/driver_tracking.dart';
import 'features/product_grid.dart';
import 'package:geolocator/geolocator.dart' show Position;
import 'core/local_notify.dart';
import 'core/startup_permissions.dart';
import 'features/experience/experience.dart';
import 'core/ad_board.dart';
import 'core/app_icons.dart';
import 'core/geo.dart';
import 'core/health_log.dart';
import 'core/launcher_look.dart';
import 'core/listing_finder.dart';
import 'core/local_store.dart';
import 'core/location_service.dart';
import 'core/market_models.dart';
import 'core/orders.dart';
import 'core/push.dart';
import 'core/remote_control.dart';
import 'features/badges_ui.dart';
import 'features/jobs_page.dart' show ApplicantsPage, JobDetailPage, JobEditorPage, JobsPage, MyJobsPage;
import 'features/jobs/cv_pages.dart' show CandidateDetailPage, CvEditorPage, CvLibraryPage;
import 'features/notification_settings_page.dart' show NotificationSettingsPage;
import 'features/privacy_page.dart' show PrivacyPage;
import 'features/profile_details.dart' show EditProfilePage;
import 'features/rides/uber_ride_page.dart' show UberRidePage;
import 'features/moderation/moderation_pages.dart' show ModeratorHubPage;
import 'features/guest_support_page.dart' show GuestSupportPage;
import 'features/support_page.dart' show SupportChatPage, SupportTicketsPage;
import 'features/track_page.dart' show TrackShipmentPage;
import 'features/listing_actions.dart' show ListingActionsButton;
import 'features/share_qr.dart' show shareListing;
import 'features/business/business_pages.dart' show ApplyPage, BusinessModePage;
import 'features/nav_bar.dart';
import 'features/publish_sheet.dart';
import 'features/bar_skins.dart';
import 'features/home_layout.dart';
import 'features/home_banners.dart';
import 'features/listing_gallery.dart';
import 'features/listing_search.dart';
import 'features/main_sections.dart';
import 'features/listings_map_page.dart';
import 'features/shared/country_flag.dart';
import 'features/live_edit.dart';
import 'features/live_preview.dart' show installLivePreview;
import 'features/comments_page.dart';
import 'features/rides/ride_request_page.dart';
import 'features/auctions_page.dart';
import 'features/ad_board_view.dart';
import 'features/cart.dart';
import 'features/chats_page.dart';
import 'features/custom_content.dart';
import 'features/kyc_page.dart' show KycPage;
import 'features/location_gate.dart';
import 'features/menu.dart';
import 'features/business/board_state.dart' show fullWidthScreens;
import 'features/business/order_alerts.dart';
import 'features/business/order_board.dart';
import 'features/business/stock_sale.dart';
import 'features/business/store_books.dart' show CostFields, CostFieldsState;
import 'features/shared/sale_tag.dart';

import 'features/business/order_screens_page.dart';
import 'features/business/store_manager.dart';
import 'features/media.dart';
import 'features/notifications_page.dart';
import 'features/notify_access_widgets.dart';
import 'features/ui_kit.dart';
import 'features/user_profile_page.dart';
import 'features/coin_store_page.dart';
import 'features/profile_page.dart';
import 'features/support_hub_page.dart' show SupportHubPage;
import 'features/promote.dart';
import 'features/update_prompt.dart';
import 'features/requests_pages.dart';
import 'theme/app_theme.dart';
import 'features/shared/uia_widgets.dart' show PickChip;

export 'core/api_client.dart';
export 'features/home_banners.dart' show HomeBanner;
export 'core/countries.dart';
export 'core/geo.dart';
export 'core/location_service.dart';
export 'core/market_models.dart';
export 'core/orders.dart';
export 'core/remote_control.dart';
export 'theme/app_theme.dart';

/// مفتاح التنقل العام (لفتح صفحة عند الضغط على إشعار الجوال).
final appNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // أخطاء إطار Flutter (أثناء البناء والرسم) تُسجّل بدل أن تُسقط التطبيق.
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('FlutterError: ${details.exceptionAsString()}');
    HealthLog.error(details.exception, details.stack);
  };
  // الأخطاء غير المعالجة في الكود غير المتزامن.
  WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
    debugPrint('Uncaught error: $error\n$stack');
    HealthLog.error(error, stack);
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
  // إذن الإشعارات يُطلب من شاشة الأذونات المخصصة (أو بالطريقة الافتراضية إن لم تُضبط).
  await LocalNotify.instance.init(requestPermission: false);
  void openPayload(String? payload) {
    final cut = payload?.indexOf('|') ?? -1;
    openFromNotification(state, cut < 0 ? '' : payload!.substring(0, cut), cut < 0 ? '' : payload!.substring(cut + 1));
  }

  LocalNotify.instance.onTap = openPayload;
  runApp(HarajSaudiApp(state: state));
  WidgetsBinding.instance.addPostFrameCallback((_) => HealthLog.opened());
  unawaited(PushService.instance.start(
    onOpen: (kind, ref) => openFromNotification(state, kind, ref),
    onReceived: () => unawaited(state.fetchNotifications()),
    onTokenChanged: () => unawaited(state.syncPush()),
  ));
  final launched = await LocalNotify.instance.launchPayload();
  if (launched != null) openPayload(launched);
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
  static const themeMotion = 'theme_motion';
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
  static const viewCountry = 'view_country';
  static const phoneVerified = 'phone_verified';
  static const hasPassword = 'has_password';
  static const mustChangePassword = 'must_change_password';
  static const verifiedUserId = 'verified_user_id';
  static const sessionToken = 'session_token';
  static const avatarPath = 'avatar_path';
  static const avatarUrl = 'avatar_url';
  static const coverUrl = 'cover_url';
  static const coverPath = 'cover_path';
  static const bio = 'bio';
  static const userLocation = 'user_location';
  static const purchaseRequests = 'purchase_requests';
  static const shippingRequests = 'shipping_requests';
  static const myListings = 'my_listings';
  static const remoteConfig = 'remote_config';
  static const installId = 'install_id';
  static const liveTracking = 'live_tracking';
  static const lastPushedAt = 'last_pushed_at';
  static const themeChosen = 'theme_chosen_by_user';
  static const listingsCache = 'listings_cache';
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

/// صور التطبيق المدمجة: ملفات داخله، فلا تحتاج إلى إنترنت.
class AppImages {
  static const String riyadhHero = 'assets/design/riyadhHero.jpg';
  static const String homeBanner = 'assets/design/homeBanner.jpg';
  static const String landCruiser = 'assets/design/landCruiser.jpg';
  static const String landCruiserInterior = 'assets/design/landCruiserInterior.jpg';
  static const String landCruiserRoad = 'assets/design/landCruiserRoad.jpg';
  static const String apartment = 'assets/design/apartment.jpg';
  static const String apartmentLiving = 'assets/design/apartmentLiving.jpg';
  static const String apartmentKitchen = 'assets/design/apartmentKitchen.jpg';
  static const String room = 'assets/design/room.jpg';
  static const String roomDesk = 'assets/design/roomDesk.jpg';
  static const String sofa = 'assets/design/sofa.jpg';
  static const String sofaDetail = 'assets/design/sofaDetail.jpg';
  static const String iphone = 'assets/design/iphone.jpg';
  static const String iphoneSide = 'assets/design/iphoneSide.jpg';

  /// عند استخدام الواجهات من تطبيق آخر (حراج أعمال) تُقرأ الصور من هذه الحزمة.
  static String? assetPackage;

  /// ملف الصورة المدمجة، أو null إن كان [url] صورة مرفوعة.
  static String? assetFor(String url) {
    if (url.startsWith('assets/')) return url;
    if (!url.startsWith('https://images.unsplash.com/')) return null;
    // بيانات قديمة حفظت رابط الصورة قبل إضافتها إلى التطبيق.
    const old = <String, String>{
      'photo-1586724237569-f3d0c1dee8c6': riyadhHero,
      'photo-1578895101408-1a36b834405b': homeBanner,
      'photo-1533473359331-0135ef1b58bf': landCruiser,
      'photo-1549399542-7e3f8b79c341': landCruiserInterior,
      'photo-1503376780353-7e6692767b70': landCruiserRoad,
      'photo-1522708323590-d24dbb6b0267': apartment,
      'photo-1502672260266-1c1ef2d93688': apartmentLiving,
      'photo-1556911220-bff31c812dba': apartmentKitchen,
      'photo-1505693416388-ac5ce068fe85': room,
      'photo-1540518614846-7eded433c457': roomDesk,
      'photo-1555041469-a586c61ea9bc': sofa,
      'photo-1493663284031-b7e3aefcae8e': sofaDetail,
      'photo-1695048133142-1a20484d2569': iphone,
      'photo-1511707171634-5f897ff02aa9': iphoneSide,
    };
    for (final e in old.entries) {
      if (url.contains(e.key)) return e.value;
    }
    return null;
  }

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
  final String iconUrl;

  /// إعلاناته إيجار بمدة.
  final bool rental;
  const CategoryItem(this.id, this.name, this.icon, {this.iconUrl = '', this.rental = false});
}

class ListingItem {
  final String id, title, categoryId, condition, region, gov, district, seller, rentalPeriod;
  final double priceSar;
  final bool sellerVerified, isAuction, isRental;
  final String imageUrl;
  final List<String> gallery;

  /// فيديو الإعلان (رابط https على السيرفر).
  final String videoUrl;
  final String description;

  /// قيم الخانات التي أضافتها الإدارة لنموذج الإعلان.
  final List<ListingAttribute> attributes;
  /// موقع الإعلان الفعلي (GPS) إن توفر.
  final GeoPoint? location;
  /// إعلان يملكه المستخدم الحالي.
  final bool createdByMe;
  bool isFeatured;
  DateTime bumpedAt;

  /// معرّف البائع على السيرفر (فارغ في الوضع التجريبي).
  final String sellerId;
  final String sellerAvatar;

  /// اسم النشاط لحساب الأعمال، أو فارغ.
  final String business;
  String get storeName => business.isEmpty ? seller : business;
  final int views;

  /// active | sold | hidden | expired
  final String status;

  /// تفاصيل المزاد من السيرفر.
  final AuctionInfo? auction;

  /// مكونات الصنف وإضافاته، وقسمه داخل متجر حساب الأعمال.
  final MenuData? menu;
  final String section;

  /// العرض الساري كما حسبه الخادم، والكمية المتبقية (null بلا حد)، وسبب إغلاق المتجر الآن.
  final ({double price, int percent})? sale;
  final int? stock;
  final String closedText;

  /// أوقف المتجر توصيل طلباته، فالاستلام منه فقط.
  final bool pickupOnly;

  /// التعليقات: العدد ومن يحق له التعليق (all | verified | followers | off).
  final int commentsCount;
  final String commentsMode;

  /// التفاعلات بالوجوه التعبيرية: عدد كل نوع، والأكثر، وتفاعلي.
  final Map<String, int> reactionCounts;
  final List<String> reactionTop;
  final String? myReaction;
  int get reactionsTotal => reactionCounts.values.fold(0, (a, b) => a + b);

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
    this.videoUrl = '',
    this.description = 'إعلان موثوق على منصة حراج السعودية مع إمكانية المعاينة المباشرة والتواصل الفوري مع البائع.',
    this.location,
    this.createdByMe = false,
    DateTime? bumpedAt,
    this.sellerId = '',
    this.sellerAvatar = '',
    this.business = '',
    this.views = 0,
    this.status = 'active',
    this.auction,
    this.attributes = const [],
    this.menu,
    this.section = '',
    this.sale,
    this.stock,
    this.closedText = '',
    this.pickupOnly = false,
    this.commentsCount = 0,
    this.commentsMode = 'all',
    this.reactionCounts = const {},
    this.reactionTop = const [],
    this.myReaction,
  }) : bumpedAt = bumpedAt ?? DateTime.now();

  bool get isActive => status == 'active';

  /// الاسم المعروض للحالة ومدة الإيجار (المخزّن معرّف ثابت، والاسم من الإدارة).
  String get conditionLabel => RemoteControl.current.optionLabel('listing.conditions', condition);
  String get rentalLabel => RemoteControl.current.optionLabel('listing.rentalPeriods', rentalPeriod);

  /// السعر مع مدة الإيجار إن وُجدت.
  String priceLabel(double price) =>
      isRental && rentalPeriod.isNotEmpty ? '${formatSar(price)} / $rentalLabel' : formatSar(price);

  /// السعر المعروض: أعلى مزايدة للمزاد، وإلا سعر الإعلان.
  double get displayPrice => auction?.displayPrice ?? sale?.price ?? priceSar;
  bool get soldOut => stock == 0;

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
        if (sellerId.isNotEmpty) 'sellerId': sellerId,
        if (sellerAvatar.isNotEmpty) 'sellerAvatar': sellerAvatar,
        if (business.isNotEmpty) 'businessName': business,
        if (gallery.isNotEmpty) 'images': gallery,
        if (videoUrl.isNotEmpty) 'videoUrl': videoUrl,
        'views': views,
        'status': status,
        if (auction != null) 'auction': auction!.toJson(),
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
          : 'لم يكتب البائع وصفاً لهذا الإعلان.',
      location: GeoPoint.fromJson(raw['location']),
      createdByMe: raw['createdByMe'] == true || raw['mine'] == true,
      bumpedAt: DateTime.tryParse(str('bumpedAt'))?.toLocal(),
      sellerId: str('sellerId'),
      sellerAvatar: str('sellerAvatar'),
      business: str('businessName'),
      gallery: raw['images'] is List
          ? (raw['images'] as List).map((e) => e.toString()).where((e) => e.startsWith('https://')).toList()
          : const [],
      videoUrl: str('videoUrl'),
      views: (raw['views'] as num?)?.toInt() ?? 0,
      status: raw['status']?.toString().isNotEmpty == true ? raw['status'].toString() : 'active',
      auction: AuctionInfo.fromJson(raw['auction']),
      attributes: ListingAttribute.listFrom(raw['attributes']),
      menu: MenuData.fromJson(raw['menu']),
      section: str('section'),
      sale: switch (raw['sale']) {
        {'price': final num price, 'percent': final num percent} => (price: price.toDouble(), percent: percent.toInt()),
        _ => null,
      },
      stock: (raw['stock'] as num?)?.toInt(),
      closedText: str('closedText'),
      pickupOnly: raw['pickupOnly'] == true,
      commentsCount: (raw['commentsCount'] as num?)?.toInt() ?? 0,
      commentsMode: raw['commentsMode']?.toString() ?? 'all',
      reactionCounts: {
        if (raw['reactions'] is Map && (raw['reactions'] as Map)['counts'] is Map)
          for (final e in ((raw['reactions'] as Map)['counts'] as Map).entries)
            e.key.toString(): (e.value as num?)?.toInt() ?? 0,
      },
      reactionTop: raw['reactions'] is Map && (raw['reactions'] as Map)['top'] is List
          ? [for (final x in (raw['reactions'] as Map)['top'] as List) x.toString()]
          : const [],
      myReaction: raw['myReaction']?.toString(),
    );
  }

  String get primaryImage =>
      imageUrl.isNotEmpty ? imageUrl : AppImages.fallbackForCategory(categoryId);

  List<String> get allImages =>
      gallery.isNotEmpty ? gallery : [primaryImage];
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

  /// الرصيد بعد الحركة كما حسبه الخادم.
  final int? balanceAfter;
  const CoinGrantItem({
    required this.recipient,
    required this.amount,
    required this.reason,
    required this.grantedAt,
    this.balanceAfter,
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

class HarajState extends ChangeNotifier with ListingFinder {
  // ───────────────────────── المظهر ─────────────────────────
  ThemeMode themeMode = ThemeMode.light;
  String themePresetId = ThemePreset.emerald.id;

  /// الثيم المطبّق الآن: الموسمي إن كان سارياً (ويتقدم على اختيار المستخدم إن ألزمته الإدارة)، وإلا المختار.
  ThemePreset get themePreset {
    final season = ThemeLibrary.season;
    if (season != null && (season.force || !allowUserThemeChange || !themeChosenByUser)) return ThemePreset.byId(season.id);
    return ThemePreset.byId(themePresetId);
  }

  /// يوقف المستخدم حركة الخلفية (الفيديو والحركة والتأثير) وتبقى صورتها.
  bool themeMotion = true;
  void setThemeMotion(bool on) {
    themeMotion = on;
    notifyListeners();
  }

  /// نمط الشريطين والأيقونات كما يطلبها الثيم المطبّق.
  void wearPreset(ThemePreset p) {
    FineLook.theme = {if (p.topSkin != null) 'topSkin': p.topSkin!, if (p.navSkin != null) 'navSkin': p.navSkin!};
    AppIcon.themed = p.iconStyle;
  }

  /// ألوان الاستوديو تخص الثيم الافتراضي؛ بقية الثيمات تظهر بألوانها هي وإلا بدا اختيارها بلا أثر.
  ThemeData buildTheme(ThemePreset preset, Brightness b) {
    final studio = preset.id == ThemeLibrary.defaultId;
    return AppTheme.build(
      preset,
      b,
      primary: studio ? brandPrimary : null,
      accent: studio ? brandAccent : null,
      buttonStyle: preset.buttonStyle ?? buttonStyle,
      buttonRadius: preset.buttonRadius ?? buttonRadius,
      cardRadius: preset.cardRadius ?? cardRadius,
      colorOverrides: studio ? colorOverrides : const {},
      surfaces: surfaces,
      typo: preset.fontFamily == null ? typography : typography.withFamily(preset.fontFamily!),
    );
  }

  /// الخطوط وأحجام المربعات وحركتها من «الخطوط والنصوص» في الإدارة.
  TypographySpec typography = const TypographySpec();

  void setThemeMode(ThemeMode mode) {
    if (themeMode == mode) return;
    themeMode = mode;
    themeChosenByUser = true;
    notifyListeners();
  }

  void setThemePreset(String id) {
    final preset = ThemePreset.byId(id);
    if (themePresetId == preset.id && themeChosenByUser) return;
    themePresetId = preset.id;
    themeChosenByUser = true;
    notifyListeners();
  }

  /// العودة لثيم الإدارة: يتبع ما تختاره الإدارة لاحقاً، ومنه الثيمات الموسمية.
  void followAppTheme() {
    themeChosenByUser = false;
    _applyDefaultTheme(lastRemoteConfig['appearance']);
    notifyListeners();
  }

  void _applyDefaultTheme(Object? look) {
    if (look is! Map) return;
    final preset = look['defaultPreset']?.toString();
    if (preset != null) themePresetId = ThemePreset.byId(preset).id;
    themeMode = switch (look['defaultMode']) {
      'dark' => ThemeMode.dark,
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => themeMode,
    };
  }

  // ─────────────────── الاتصال بالسيرفر ───────────────────
  // رابط السيرفر ومفتاح التطبيق يُثبّتان وقت البناء:
  // flutter build apk --dart-define=BACKEND_URL=... --dart-define=APP_API_KEY=...
  // لا يوجد في تطبيق المستخدم أي مفتاح إدارة أو إعدادات حساسة.
  static const String _envBackendUrl = String.fromEnvironment('BACKEND_URL');
  static const String _envAppKey = String.fromEnvironment('APP_API_KEY');

  static String _safeUrl(String raw) {
    try {
      return ApiClient.normalizeBaseUrl(raw);
    } on ApiException {
      return '';
    }
  }

  /// هل رابط السيرفر مثبّت في نسخة البناء.
  static bool get hasBuiltInBackend => _safeUrl(_envBackendUrl).isNotEmpty;

  String paypalBackendUrl = _safeUrl(_envBackendUrl);
  String appApiKey = _envAppKey;

  BackendStatus backendStatus = _safeUrl(_envBackendUrl).isEmpty
      ? BackendStatus.notConfigured
      : BackendStatus.checking;
  String backendMessage = _safeUrl(_envBackendUrl).isEmpty
      ? 'لم يتم ضبط رابط السيرفر بعد'
      : 'جاري فحص الاتصال...';
  String paypalMode = '';
  DateTime? lastSyncAt;
  String? lastBackendError;

  bool get isBackendReady =>
      backendStatus == BackendStatus.online ||
      backendStatus == BackendStatus.degraded;

  @override
  ApiClient get api => ApiClient(
        baseUrl: paypalBackendUrl,
        appKey: appApiKey,
        userToken: sessionToken ?? '',
        viewCountry: viewCountry,
        onMaintenance: _onMaintenance,
      );

  /// الخادم في وضع الصيانة: شاشة الصيانة فوراً بدل رسالة خطأ عامة، وتزول مع أول جلب إعدادات ناجح.
  void _onMaintenance(String message) {
    final note = RegExp(r'[\u0600-\u06FF]').hasMatch(message) ? message : maintenanceMessage;
    if (maintenanceMode && note == maintenanceMessage) return;
    maintenanceMode = true;
    maintenanceMessage = note;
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
    backendMessage = 'جاري الاتصال بالسيرفر...';
    notifyListeners();
    try {
      // السيرفر المجاني ينام بعد فترة خمول ويحتاج حتى دقيقة ليستيقظ.
      final data = await ApiClient(
        baseUrl: paypalBackendUrl,
        appKey: appApiKey,
        timeout: const Duration(seconds: 75),
      ).get('/health');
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

  // ─────────────── قياس التثبيت والفتح (عدد فقط، بدون بيانات شخصية) ───────────────
  String installId = '';
  bool _openSent = false;

  Future<void> sendTelemetry({bool open = false}) async {
    if (!liveMode || installId.isEmpty) return;
    try {
      final info = await readDeviceInfo();
      await api.post('/api/telemetry', {
        'installId': installId,
        'event': open ? 'open' : 'heartbeat',
        'platform': info['platform'] ?? '',
        'appVersion': info['appVersion'] ?? '',
        'build': appBuild,
      });
      final health = HealthLog.take();
      if (health != null) await api.post('/api/telemetry/health', {'installId': installId, 'build': appBuild, ...health});
    } catch (_) {}
  }

  // ─────────────── مشاركة الموقع المباشر (اختيار المستخدم) ───────────────
  bool enableLiveTracking = true;
  bool listingsPaid = true;

  /// إعدادات تطبيق «حراج أعمال» الذي يعيد استخدام نفس الحالة والواجهات.
  bool allowGuest = true;
  String appTitleOverride = '';
  String get displayAppName => appTitleOverride.isNotEmpty ? appTitleOverride : appName;

  /// دخول المشرفين بصلاحيات الإشراف فقط (الإدارة العليا من تطبيق الإدارة).
  void Function(BuildContext context)? staffLogin;
  bool liveTracking = false;
  DateTime? liveTrackingLastSent;
  final LiveTracker _tracker = LiveTracker();
  DateTime _lastLiveSend = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> startLiveTracking() async {
    _requireLiveSession();
    if (!enableLiveTracking) throw const AppValidationException('مشاركة الموقع متوقفة حالياً من الإدارة.');
    // يطلب الإذن ويتأكد من تشغيل GPS قبل البدء (يرمي LocationException برسالة واضحة).
    final first = await captureLocation();
    await _sendLive(first.latitude, first.longitude, first.accuracyMeters, null, force: true);
    if (!driver.running) {
      await _tracker.start(
        (pos) => _sendLive(pos.latitude, pos.longitude, pos.accuracy, pos.speed),
      );
    }
    liveTracking = true;
    notifyListeners();
  }

  Future<void> stopLiveTracking() async {
    await _tracker.stop();
    liveTracking = false;
    notifyListeners();
    if (canSyncWithServer) {
      try {
        await api.post('/api/me/location/stop', {});
      } catch (_) {}
    }
  }

  Future<void> _sendLive(double lat, double lng, double? accuracy, double? speed, {bool force = false}) async {
    final now = DateTime.now();
    if (!force && now.difference(_lastLiveSend).inSeconds < 25) return;
    if (!canSyncWithServer) return;
    _lastLiveSend = now;
    try {
      await api.post('/api/me/location', {
        'lat': lat,
        'lng': lng,
        if (accuracy != null) 'accuracy': accuracy,
        if (speed != null && speed >= 0) 'speed': speed,
      });
      liveTrackingLastSent = now;
      notifyListeners();
    } catch (_) {}
  }

  /// يستأنف التتبع عند فتح التطبيق إذا كان المستخدم فعّله سابقاً.
  Future<void> resumeLiveTrackingIfEnabled() async {
    if (!liveTracking || _tracker.running || driver.running || !canSyncWithServer || !enableLiveTracking) return;
    try {
      await _tracker.start((pos) => _sendLive(pos.latitude, pos.longitude, pos.accuracy, pos.speed));
    } catch (_) {}
  }

  /// موقع السائق والمندوب المباشر.
  late final DriverTracking driver = DriverTracking(this);
  Future<void> pauseOwnTracker() => _tracker.stop();
  void feedOwnTracker(Position pos) {
    if (liveTracking) unawaited(_sendLive(pos.latitude, pos.longitude, pos.accuracy, pos.speed));
  }

  // ─────────────── البلاغات ───────────────
  Future<void> submitReport({required String type, required String id, required String reason, String details = ''}) async {
    _requireLiveSession();
    await api.post('/api/reports', {'targetType': type, 'targetId': id, 'reason': reason, if (details.isNotEmpty) 'details': details});
  }

  // ─────────────── الدعم الفني ───────────────
  Map<String, dynamic>? supportTicket;

  /// المحادثة العامة، أو التي بمعرّفها [id]، أو التي تخص طلباً أو إعلاناً.

  Future<void> fetchSupportTicket({String id = '', String kind = '', String ref = ''}) async {
    _requireLiveSession();
    final data = await api.get('/api/support/ticket${id.isNotEmpty ? '?id=${Uri.encodeComponent(id)}' : kind.isEmpty ? '' : '?kind=$kind&ref=${Uri.encodeComponent(ref)}'}');
    supportTicket = data['ticket'] is Map ? Map<String, dynamic>.from(data['ticket'] as Map) : null;
    notifyListeners();
  }

  Future<void> sendSupportMessage(String text, {String kind = '', String ref = ''}) async {
    final clean = text.trim();
    if (clean.isEmpty) throw const AppValidationException('اكتب رسالتك');
    _requireLiveSession();
    final data = await api.post('/api/support/ticket', {
      'text': clean,
      if (supportTicket != null) 'ticketId': supportTicket!['id'],
      if (kind.isNotEmpty) 'ref': {'kind': kind, 'id': ref},
    });
    supportTicket = data['ticket'] is Map ? Map<String, dynamic>.from(data['ticket'] as Map) : null;
    notifyListeners();
  }

  /// طلب شحن عبر الدعم الفني: يفتح محادثته، ويضيف المشرف العملات منها.
  Future<void> requestSupportTopUp(int coins, {bool custom = false}) async {
    _requireLiveSession();
    final data = await api.post('/api/support/topup', {'coins': coins, if (custom) 'custom': true});
    supportTicket = data['ticket'] is Map ? Map<String, dynamic>.from(data['ticket'] as Map) : null;
    notifyListeners();
  }

  Future<void> closeSupportTicket() async {
    _requireLiveSession();
    await api.post('/api/support/ticket/close', {if (supportTicket != null) 'ticketId': supportTicket!['id']});
    supportTicket = null;
    notifyListeners();
  }

  /// فحص الاتصال ثم سحب الأسعار والباقات (يُستدعى عند التشغيل وحفظ الرابط).
  Future<bool> refreshBackend() async {
    final healthy = await checkBackendHealth();
    if (!healthy) return false;
    final ok = await syncConfigFromBackend();
    unawaited(sendTelemetry(open: !_openSent));
    _openSent = true;
    if (canSyncWithServer) await syncUserData();
    return ok;
  }

  /// معرف المستخدم الحالي كما يُرسل للسيرفر: معرف الرقم الموثّق إن وجد.
  String get currentUserId =>
      verifiedUserId ??
      registerOrGetUser(name: userName, phone: userPhone).uniqueIp;

  // ─────────── الملف الشخصي، الموقع، طلبات الشراء والشحن ───────────
  LocationService locationService = const DeviceLocationService();
  String? avatarPath;
  @override
  GeoPoint? userLocation;
  final List<PurchaseRequest> purchaseRequests = [];
  final List<ShippingRequest> shippingRequests = [];

  void setCoverPath(String path) {
    coverPath = path.trim();
    notifyListeners();
  }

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
    unawaited(reportDevice());
    return point;
  }

  /// موقع يختاره المستخدم يدوياً (من القوائم أو الخريطة) بدل GPS.
  void setManualLocation(GeoPoint point) {
    if (!point.isValid) return;
    userLocation = point;
    notifyListeners();
    unawaited(reportDevice());
  }

  /// يرسل نوع الجهاز وآخر موقع محفوظ للسيرفر (يظهر للإدارة فقط).
  Future<void> reportDevice() async {
    if (!canSyncWithServer) return;
    try {
      final info = await readDeviceInfo();
      final loc = userLocation;
      await api.post('/api/me/device', {
        'device': info,
        if (loc != null && loc.isValid)
          'location': {
            'lat': loc.latitude,
            'lng': loc.longitude,
            if (loc.city != null) 'city': loc.city,
            if (loc.district != null) 'district': loc.district,
            if (loc.country != null) 'country': loc.country,
          },
      });
    } catch (_) {
      // معلومة إضافية للإدارة؛ لا نزعج المستخدم بفشلها.
    }
  }

  List<ListingItem> get myListings => liveMode
      ? List.unmodifiable(_myServerListings)
      : listings.where((l) => l.createdByMe).toList();

  bool isOwnListing(ListingItem l) =>
      l.createdByMe ||
      // تشابه الأسماء لا يعني الملكية: المعرّف هو الحكم، والاسم لإعلانات الوضع التجريبي بلا معرّف فقط.
      (l.sellerId.isNotEmpty
          ? l.sellerId == verifiedUserId
          : !liveMode && !isGuest && l.seller == userName);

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
    notifyListeners();
    if (liveMode && canSyncWithServer) {
      // يصل الطلب للبائع كرسالة حقيقية مع موقع المشتري.
      unawaited(startChat(
        listing,
        'طلب ${listing.isRental ? 'حجز' : 'شراء'}: ${listing.title}\nعرضي: ${formatSar(offerPrice)}${note.trim().isEmpty ? '' : '\nملاحظة: ${note.trim()}'}',
        location: location,
      ).then((_) {}, onError: (Object _) {}));
    }
    unawaited(_pushRequest('purchase', request.toJson()));
    return request;
  }

  void cancelPurchaseRequest(String id) {
    for (final r in purchaseRequests) {
      if (r.id == id && r.isOpen) {
        r.status = PurchaseStatus.cancelled;
        notifyListeners();
        if (r.synced) unawaited(_cancelOnServer('purchase', id));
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
    String service = '',
    Map<String, dynamic>? parcel,
    String payment = '',
    bool push = true,
  }) {
    if (!enableShipping) {
      throw const AppValidationException('خدمة طلب السيارات متوقفة مؤقتاً.');
    }
    if (isGuest) {
      throw const AppValidationException('سجّل الدخول أولاً لطلب سيارة.');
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
      payment: payment,
      helpers: helpers,
      note: note.trim(),
      contactPhone: userPhone,
      service: service,
      parcel: parcel,
    );
    shippingRequests.insert(0, request);
    userLocation = dropoff;
    notifyListeners();
    if (push) unawaited(_pushRequest('shipping', request.toJson()));
    return request;
  }

  /// يرسل طلب السيارة للسيرفر وينتظر التأكيد (السيرفر يحسب السعر ويبدأ الإرسال لأقرب سائق).
  /// إذا رفض السيرفر البيانات يُحذف الطلب محلياً وتظهر رسالة الخطأ للمستخدم.
  Future<void> confirmShippingRequest(ShippingRequest r) async {
    if (!canSyncWithServer) return;
    try {
      final data = await api.post('/api/requests/shipping', r.toJson());
      final raw = data['request'];
      if (raw is Map<String, dynamic>) applyRequestUpdate('shipping', raw);
    } on ApiException catch (e) {
      _handleSessionError(e);
      final rejected = e.statusCode != null && e.statusCode! >= 400 && e.statusCode! < 500 && e.statusCode != 401 && e.statusCode != 429;
      if (rejected) {
        shippingRequests.removeWhere((x) => x.id == r.id);
        notifyListeners();
      }
      rethrow;
    }
  }

  void cancelShippingRequest(String id) {
    for (final r in shippingRequests) {
      if (r.id == id && r.isOpen) {
        r.status = ShippingStatus.cancelled;
        notifyListeners();
        if (r.synced) unawaited(_cancelOnServer('shipping', id));
        return;
      }
    }
  }

  // ─────────────── التحقق من رقم الجوال (SMS) ───────────────
  @override
  String countryIso = Countries.defaultIso;
  bool phoneVerified = false;
  String? verifiedUserId;
  String? sessionToken;
  String smsProvider = '';

  Country get country => Countries.byIso(countryIso);

  // ─────────────── تبديل الدول أعلى الرئيسية ───────────────
  /// ما اختاره المستخدم: رمز دولة، أو `ALL`، أو فارغ إن لم يختر.
  @override
  String viewCountry = '';

  /// الدول التي سمحت له الإدارة برؤيتها، ودولته أولها. فارغة لمن يرى دولة واحدة فلا يظهر التبديل.
  List<String> countryChoices = const [];

  /// المعروض الآن كما يراه الخادم.
  String viewing = 'ALL';

  /// الدولة التي تُعرض مدنها وشكلها: المختارة، أو دولته.
  String get shownCountry => countryChoices.contains(viewCountry) ? viewCountry : countryIso;
  bool get viewingAway => shownCountry != countryIso;

  /// لوحات أغلقها المستخدم حتى يفتح التطبيق من جديد.
  final closedBoards = <String>{};
  void closeBoard(String id) {
    closedBoards.add(id);
    notifyListeners();
  }

  /// يعرض دولة بإعلاناتها وثيمها وأقسامها، أو «الكل» بثيم دولته.
  Future<void> showCountry(String iso) async {
    if (iso == viewing && viewCountry.isNotEmpty) return;
    viewCountry = viewing = iso;
    setCategory('all');
    clearFilters();
    await Future.wait([syncConfigFromBackend(silent: true), fetchListings(), loadGeo()]);
  }

  void setCountry(String iso) {
    countryIso = Countries.byIso(iso).iso;
    notifyListeners();
    unawaited(loadGeo());
    _syncCountry();
  }

  /// تغيّرت الدولة بعد آخر إعدادات: يُجلب مظهرها وأقسامها وإعلاناتها.
  void _syncCountry() {
    if (!liveMode || _configCountry == null || _configCountry == countryIso) return;
    unawaited(syncConfigFromBackend(silent: true));
    unawaited(fetchListings());
  }

  String _geoCountry = '';

  /// يحمّل مناطق ومدن وأحياء دولة المستخدم فقط، ويضبط التصفية على أول منطقة فيها.
  static const allCities = 'كل المدن';
  static const allDistricts = 'كل الأحياء';

  Future<void> loadGeo({bool force = false}) async {
    if (!liveMode || (!force && _geoCountry == shownCountry)) return;
    try {
      final asked = shownCountry;
      final data = await api.get('/api/geo?country=$asked');
      final raw = data['regions'];
      if (raw is! Map) return;
      final next = <String, Map<String, List<String>>>{
        for (final r in raw.entries)
          if (r.value is Map)
            r.key.toString(): {
              for (final c in (r.value as Map).entries)
                c.key.toString(): (c.value is List) ? (c.value as List).map((e) => e.toString()).toList() : <String>[],
            },
      };
      if (asked != shownCountry) return;
      _geoCountry = asked;
      geo = next;
      if (!geo.containsKey(region)) {
        region = geo.keys.isEmpty ? '' : geo.keys.first;
        gov = '';
        district = '';
        useGeoFilter = false;
      }
      notifyListeners();
    } catch (_) {
      // تبقى القائمة الحالية؛ تُعاد المحاولة عند التحديث التالي.
    }
  }

  /// تطابق مرن لأسماء المناطق (منطقة/ولاية/محافظة/حي) بين الإعلان والتصفية.
  static bool geoMatches(String a, String b) {
    String n(String v) => v
        .replaceAll(RegExp(r'^(منطقة|ولاية|محافظة|إمارة|بلدية|حي)\s+'), '')
        .replaceAll('ـ', '')
        .trim();
    final x = n(a), y = n(b);
    if (x.isEmpty || y.isEmpty) return false;
    return x == y || x.contains(y) || y.contains(x);
  }

  /// تغيير رقم الجوال: يرسل رمزاً للرقم الجديد.
  Future<OtpRequest> requestPhoneChange(String rawInput, String iso) async {
    _requireLiveSession();
    final phoneInput = normalizeDigits(rawInput);
    final localError = validateLocalPhone(phoneInput);
    if (localError != null) throw ApiException(localError, code: ApiErrorCodes.invalidPhone);
    final data = await api.post('/api/auth/otp/send', {
      'phone': phoneInput.trim(),
      'country': iso,
      'locale': 'ar',
      'purpose': 'change',
    });
    return OtpRequest(
      phoneE164: data['phone']?.toString() ?? phoneInput,
      resendAfterSec: (data['resendAfterSec'] as num?)?.toInt() ?? 60,
      devCode: data['devCode']?.toString(),
    );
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

  /// purpose: register (مستخدم جديد) | reset (نسيت كلمة المرور) | فارغ للدخول برمز.
  Future<OtpRequest> requestOtp(String rawInput, {String purpose = ''}) async {
    final phoneInput = normalizeDigits(rawInput);
    final localError = validateLocalPhone(phoneInput);
    if (localError != null) {
      throw ApiException(localError, code: ApiErrorCodes.invalidPhone);
    }
    final data = await api.post('/api/auth/otp/send', {
      'phone': phoneInput.trim(),
      'country': countryIso,
      'locale': 'ar',
      if (purpose.isNotEmpty) 'purpose': purpose,
    });
    final phone = data['phone']?.toString() ?? '';
    if (!phone.startsWith('+')) {
      throw const ApiException('حدث خطأ غير متوقع. حاول مرة أخرى.');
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
      if (name.trim().isNotEmpty) 'name': name.trim(),
    });
    if (data['verified'] != true) {
      throw const ApiException('تعذر تأكيد الرقم، حاول مرة أخرى.');
    }
    _applyAuth(data, fallbackPhone: phoneE164, name: name);
    hasPassword = data['hasPassword'] == true;
    mustChangePassword = data['mustChangePassword'] == true;
    _otpAt = DateTime.now();
    _passwordKnown = true;
    if (data['passwordLogin'] is bool) passwordLogin = data['passwordLogin'] as bool;
    notifyListeners();
    unawaited(syncUserData());
  }

  // ───────────── كلمة المرور الثابتة (تقلل رسائل SMS) ─────────────
  bool passwordLogin = true;
  bool hasPassword = false;

  /// حساب أنشأته الإدارة بكلمة مرور مؤقتة: لا يُستخدم قبل تغييرها، ويفرض ذلك الخادم.
  bool mustChangePassword = false;

  /// المؤقتة التي دخل بها الآن (في الذاكرة فقط) حتى لا يكتبها مرتين.
  String? _tempPassword;
  DateTime? _otpAt;

  /// يطلبها إن أُغلق التطبيق قبل تغييرها. الدخول برمز SMS يغني عنها 15 دقيقة في الخادم.
  bool get needsTempPassword =>
      mustChangePassword && _tempPassword == null && (_otpAt == null || DateTime.now().difference(_otpAt!) > const Duration(minutes: 14));

  /// true بعد «نسيت كلمة المرور» حتى يعيّن المستخدم كلمة جديدة.
  bool passwordResetPending = false;

  /// تسجيل جديد من «حساب أعمال» في شاشة الدخول: تُفتح صفحة تقديم حساب الأعمال بعد الدخول.
  bool openBusinessAfterLogin = false;

  /// بعد أول تحقق برمز SMS يجب تعيين كلمة مرور ثابتة قبل دخول التطبيق.
  bool get mustSetPassword =>
      liveMode && passwordLogin && phoneVerified && (sessionToken?.isNotEmpty ?? false) &&
      ((_passwordKnown && !hasPassword) || passwordResetPending || mustChangePassword);

  /// لا نطلب كلمة مرور قبل أن يؤكد السيرفر حالتها (يمنع وميض الصفحة للجلسات القديمة).
  bool _passwordKnown = false;

  void _applyAuth(Map<String, dynamic> data, {required String fallbackPhone, String name = ''}) {
    userPhone = data['phone']?.toString() ?? fallbackPhone;
    final serverName = data['name']?.toString() ?? '';
    // اسم السيرفر هو المعتمد (تغييره يمر بموافقة الإدارة).
    if (serverName.isNotEmpty) {
      userName = serverName;
    } else if (name.trim().isNotEmpty) {
      userName = name.trim();
    }
    verifiedUserId = data['userId']?.toString();
    sessionToken = data['token']?.toString();
    phoneVerified = true;
    isLoggedIn = true;
    isGuest = false;
    registerOrGetUser(name: userName, phone: userPhone, initialCoins: goldCoins);
  }

  /// الدخول برقم الجوال وكلمة المرور بدون رسالة SMS.
  Future<void> loginWithPassword(String rawPhone, String password) async {
    final phoneInput = normalizeDigits(rawPhone);
    final localError = validateLocalPhone(phoneInput);
    if (localError != null) throw ApiException(localError, code: ApiErrorCodes.invalidPhone);
    if (password.isEmpty) throw const AppValidationException('أدخل كلمة المرور');
    final data = await api.post('/api/auth/login', {
      'phone': phoneInput.trim(),
      'country': countryIso,
      'password': password,
    });
    if (data['verified'] != true) throw const ApiException('تعذر تسجيل الدخول، حاول مرة أخرى.');
    _applyAuth(data, fallbackPhone: phoneInput);
    final c = data['country']?.toString();
    if (c != null && c.isNotEmpty) countryIso = Countries.byIso(c).iso;
    hasPassword = true;
    mustChangePassword = data['mustChangePassword'] == true;
    _tempPassword = mustChangePassword ? password : null;
    _otpAt = null;
    _passwordKnown = true;
    passwordResetPending = false;
    notifyListeners();
    unawaited(syncUserData());
  }

  /// تعيين كلمة المرور (أول مرة أو بعد نسيانها) أو تغييرها بالحالية.
  Future<void> setPassword(String password, {String? currentPassword}) async {
    if (password.length < 6) throw const AppValidationException('كلمة المرور 6 خانات على الأقل');
    _requireLiveSession();
    final current = currentPassword ?? _tempPassword;
    final data = await api.post('/api/auth/password', {
      'password': password,
      if (current != null && current.isNotEmpty) 'currentPassword': current,
    });
    // تغيير كلمة المرور يُنهي الجلسات الأخرى، وقد يعيد الخادم رمز جلسة جديداً لهذا الجهاز.
    final t = data['token']?.toString();
    if (t != null && t.isNotEmpty) sessionToken = t;
    hasPassword = true;
    passwordResetPending = false;
    final wasTemporary = mustChangePassword;
    mustChangePassword = false;
    _tempPassword = null;
    notifyListeners();
    // بيانات الحساب لا يرسلها الخادم قبل تغيير المؤقتة.
    if (wasTemporary) unawaited(syncUserData());
  }

  /// إن رقّت الإدارة العليا هذا المستخدم لمشرف: المسمى والصلاحيات الممنوحة.
  Map<String, dynamic>? moderator;
  bool get isModerator => moderator != null;

  /// صلاحيات الإشراف الفعلية من السيرفر (لإخفاء أي خيار ليس من صلاحيات المستخدم).
  Set<String> modPermissions = const {};
  bool hasModPermission(String p) => isModerator && modPermissions.contains(p);

  /// حساب الأعمال: النوع (سائق، تاجر...) والحالة (pending | approved | rejected | suspended).
  Map<String, dynamic>? partnerInfo;
  /// المتاجر التي أعمل فيها موظفاً ودعوات العمل: jobs و invites.
  Map<String, dynamic> storeWork = const {};
  String get partnerStatus => partnerInfo?['status']?.toString() ?? 'none';
  String get partnerType => partnerInfo?['type']?.toString() ?? '';

  /// اسم زر حساب الأعمال في «حسابي»: «ترقية الحساب» قبل الموافقة، واسم الحساب بعدها.
  String get businessTileTitle {
    if (partnerStatus == 'approved') {
      return switch (partnerType) {
        'driver' => 'رحلاتي',
        'merchant' => 'متجري',
        'car_showroom' || 'furniture_showroom' => 'معرضي',
        'real_estate' => 'مكتبي',
        'hotel' => 'فندقي',
        'restaurant' => 'مطعمي',
        'apartment_owner' => 'شققي',
        _ => 'حسابي التجاري',
      };
    }
    return switch (partnerStatus) {
      'pending' => 'الترقية قيد المراجعة',
      'rejected' => 'أعد طلب الترقية',
      'suspended' => 'حساب الأعمال موقوف',
      _ => 'ترقية الحساب',
    };
  }

  /// تحديث حالة الحساب (الإشراف وحساب الأعمال) بعد تغييرها.
  Future<void> refreshAccountStatus() => _fetchAuthStatus();

  Future<void> _fetchAuthStatus() async {
    try {
      final data = await api.get('/api/auth/me');
      final u = data['user'];
      if (u is Map) {
        hasPassword = u['hasPassword'] == true;
        mustChangePassword = u['mustChangePassword'] == true;
        _passwordKnown = true;
        final m = u['moderator'];
        moderator = m is Map && m['active'] != false ? Map<String, dynamic>.from(m) : null;
        final perms = u['permissions'];
        modPermissions = perms is List ? {for (final x in perms) x.toString()} : const {};
        if (moderator != null && modPermissions.isEmpty) moderator = null;
        testInfo = u['test'] is Map ? Map<String, dynamic>.from(u['test'] as Map) : null;
        final pt = u['partner'];
        partnerInfo = pt is Map ? Map<String, dynamic>.from(pt) : null;
        final work = u['business'];
        storeWork = work is Map ? Map<String, dynamic>.from(work) : const {};
        // طلب جارٍ منذ آخر فتح: يعود الموقع المباشر دون فتح صفحة الأعمال.
        if ((partnerInfo?['activeTrips'] as num? ?? 0) > 0) unawaited(driver.resume());
        // السائق المتصل يستقبل الطلبات بعد إعادة فتح التطبيق أيضاً.
        if (partnerInfo?['online'] == true) unawaited(driver.resume());
        alerts.sync();
        notifyListeners();
      }
    } catch (_) {
      // تبقى الحالة كما هي، ولا نجبر المستخدم على شيء.
    }
  }

  /// حسابات التجربة المتاحة له ودوره الحالي، أو null لغير المختبِر.
  Map<String, dynamic>? testInfo;

  /// ينتقل إلى حساب تجربة بدور [role]، أو «me» لحسابه الأصلي.
  Future<void> switchTestAccount(String role) async {
    final data = await api.post('/api/test/switch', {'role': role});
    if (data['verified'] != true) throw const ApiException('تعذر تسجيل الدخول، حاول مرة أخرى.');
    logout();
    _applyAuth(data, fallbackPhone: '');
    final c = data['country']?.toString();
    if (c != null && c.isNotEmpty) countryIso = Countries.byIso(c).iso;
    hasPassword = true;
    _passwordKnown = true;
    notifyListeners();
    await syncUserData();
  }

  void startPasswordReset() {
    passwordResetPending = true;
    notifyListeners();
  }

  void cancelPasswordReset() {
    passwordResetPending = false;
    notifyListeners();
  }

  // ─────────────────────── PayPal ───────────────────────
  String? pendingOrderId;
  int? pendingOrderCoins;
  bool paymentInProgress = false;

  /// تعبئة عنوان الدفع من موقع المستخدم (تتحكم بها الإدارة).
  bool paypalPrefill = true;

  /// موقع حديث لتعبئة عنوان الدفع. تعذّره لا يوقف الدفع.
  Future<GeoPoint?> _paymentPoint() async {
    final saved = userLocation;
    if (saved != null && saved.isFresh(const Duration(hours: 12))) return saved;
    try {
      return await captureLocation().timeout(const Duration(seconds: 10));
    } catch (_) {
      return saved;
    }
  }

  Future<Map<String, dynamic>> createPayPalOrder(int coins, {bool custom = false, bool locate = false}) async {
    if (!paypalOn) {
      throw const ApiException('الدفع عبر PayPal متوقف حالياً من الإدارة.');
    }
    if (paymentInProgress) {
      throw const ApiException('هناك عملية دفع قيد التنفيذ، انتظر قليلاً.');
    }
    if (liveMode && !canSyncWithServer) {
      throw const ApiException('وثّق رقم جوالك أولاً حتى تُضاف العملات لحسابك.');
    }
    paymentInProgress = true;
    notifyListeners();
    try {
      final at = locate ? await _paymentPoint() : null;
      final data = await api.post('/api/paypal/create-order', {
        'coins': coins,
        'userId': currentUserId,
        if (at != null) 'location': {'lat': at.latitude, 'lng': at.longitude},
        if (custom) 'custom': true,
      });
      final orderId = data['orderId']?.toString() ?? '';
      final approveUrl = data['approveUrl']?.toString() ?? '';
      if (orderId.isEmpty || Uri.tryParse(approveUrl)?.hasScheme != true) {
        throw const ApiException('تعذر إنشاء طلب الدفع. حاول مرة أخرى.');
      }
      pendingOrderId = orderId;
      pendingOrderCoins = (data['coins'] as num?)?.toInt() ?? coins;
      startPaymentWatch();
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
        totalPaypalOps++;
        if (liveMode && canSyncWithServer) {
          // الرصيد الحقيقي من محفظة السيرفر.
          unawaited(refreshWallet());
        } else {
          goldCoins += credited;
          final rec = usersDb[currentUserId];
          if (rec != null) rec.walletCoins = goldCoins;
        }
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
    _payWatch?.cancel();
    _payWatch = null;
    if (notify) notifyListeners();
  }

  // ───── متابعة الدفع تلقائياً: تظهر العملات فور نجاح الدفع دون الضغط على أي زر ─────
  Timer? _payWatch;
  DateTime? _payWatchStarted;
  bool _checkingPayment = false;

  void startPaymentWatch() {
    _payWatch?.cancel();
    _payWatchStarted = DateTime.now();
    _payWatch = Timer.periodic(const Duration(seconds: 4), (_) => checkPendingPayment());
  }

  /// يتحقق من طلب الدفع المعلّق: عند النجاح تُضاف العملات وتظهر رسالة، وعند الفشل يظهر السبب.
  /// [tryCapture] عند الرجوع للتطبيق: يطلب تأكيد الدفع إن لم يكن قد تأكد بعد.
  Future<void> checkPendingPayment({bool tryCapture = false}) async {
    final id = pendingOrderId;
    if (id == null || paypalBackendUrl.isEmpty) {
      _payWatch?.cancel();
      return;
    }
    if (_payWatchStarted != null && DateTime.now().difference(_payWatchStarted!) > const Duration(minutes: 30)) {
      _payWatch?.cancel();
    }
    if (_checkingPayment) return;
    _checkingPayment = true;
    try {
      final d = await api.get('/api/paypal/order-status/${Uri.encodeComponent(id)}');
      var status = d['status']?.toString() ?? '';
      var coins = (d['coins'] as num?)?.toInt() ?? pendingOrderCoins ?? 0;
      var reason = d['reason']?.toString() ?? '';
      if (tryCapture && (status == 'CREATED' || status == 'APPROVED')) {
        try {
          final c = await api.post('/api/paypal/capture-order', {'orderId': id, 'userId': currentUserId});
          if (c['status'] == 'COMPLETED') {
            status = 'COMPLETED';
            coins = (c['coins'] as num?)?.toInt() ?? coins;
          }
        } on ApiException catch (e) {
          if (e.code == ApiErrorCodes.alreadyCaptured) {
            status = 'COMPLETED';
          } else if (e.code == ApiErrorCodes.paymentDeclined) {
            status = 'DECLINED';
            reason = e.message;
          }
          // لم يدفع المشتري بعد: نستمر في الانتظار بهدوء.
        }
      }
      if (pendingOrderId != id) return;
      if (status == 'COMPLETED') {
        clearPendingOrder(notify: false);
        totalPaypalOps++;
        if (liveMode && canSyncWithServer) {
          await refreshWallet();
        } else {
          goldCoins += coins;
          final rec = usersDb[currentUserId];
          if (rec != null) rec.walletCoins = goldCoins;
        }
        notifyListeners();
        AppSounds.play('coins');
        _showPaymentResult(true, 'أُضيفت $coins عملة إلى رصيدك.');
      } else if (status == 'DECLINED' || status == 'CANCELLED') {
        clearPendingOrder();
        _showPaymentResult(false, reason.isNotEmpty ? reason : 'لم تتم عملية الدفع ولم يُخصم أي مبلغ.',
            cancelled: status == 'CANCELLED');
      }
    } on ApiException catch (e) {
      if (e.code == ApiErrorCodes.orderNotFound) clearPendingOrder();
    } catch (_) {
      // انقطاع مؤقت: المحاولة التالية بعد ثوانٍ.
    } finally {
      _checkingPayment = false;
    }
  }

  void _showPaymentResult(bool ok, String message, {bool cancelled = false}) {
    final ctx = appNavigatorKey.currentContext;
    if (ctx == null || !ctx.mounted) return;
    showDialog<void>(
      context: ctx,
      builder: (d) {
        final p = d.palette;
        return AlertDialog(
          icon: Icon(
            ok ? Icons.check_circle_rounded : (cancelled ? Icons.info_rounded : Icons.error_rounded),
            color: ok ? p.success : (cancelled ? p.gold : p.danger),
            size: 54,
          ),
          title: Text(ok ? 'تم الدفع بنجاح' : (cancelled ? 'أُلغيت عملية الدفع' : 'لم تتم عملية الدفع'), textAlign: TextAlign.center),
          content: Text(message, textAlign: TextAlign.center, style: const TextStyle(height: 1.6)),
          actions: [
            FilledButton(onPressed: () => Navigator.pop(d), child: Text(ok ? 'تم' : 'حسناً')),
          ],
        );
      },
    );
  }

  // ─────────────────── مزامنة الإعدادات ───────────────────
  static double get usdToSar => setting('payments.sarPerUsd', 3.75);

  DateTime? _lastConfigAttempt;
  bool _configSyncing = false;

  /// جلب إعدادات الإدارة إن مضى [minAge] على آخر محاولة (عند الرجوع للتطبيق ومع المؤقت الدوري).
  /// يفشل بصمت: تبقى آخر إعدادات سارية. ولا يعمل أثناء «التحرير المباشر» حتى لا تضيع المعاينة.
  /// دولة آخر إعدادات وصلت: لكل دولة مظهرها وأقسامها ورسائلها.
  String? _configCountry;
  bool countryBlocked = false;
  String countryMessage = '';

  Future<bool> refreshConfigIfStale({Duration minAge = const Duration(seconds: 60)}) async {
    if (!liveMode || _configSyncing || LiveEdit.instance.enabled) return false;
    final last = _lastConfigAttempt;
    if (last != null && DateTime.now().difference(last) < minAge) return false;
    return syncConfigFromBackend(silent: true);
  }

  Future<bool> syncConfigFromBackend({bool silent = false}) async {
    if (paypalBackendUrl.isEmpty) {
      lastBackendError = 'لم يتم ضبط رابط السيرفر بعد';
      notifyListeners();
      return false;
    }
    _lastConfigAttempt = DateTime.now();
    _configSyncing = true;
    try {
      final asked = countryIso, seen = viewCountry;
      final data = await api.get('/api/config?country=$asked');
      // بدّل الدولة أثناء الجلب: الرد الأقدم لا يعيد شكل السابقة.
      if (seen != viewCountry) return false;
      _configCountry = asked;
      // بدأ مشرف «التحرير المباشر» أثناء الجلب: لا نمسح معاينته.
      if (silent && LiveEdit.instance.enabled) return false;
      final rules = data['pricingRules'];
      if (rules is Map<String, dynamic>) {
        updatePricingRules(
          auctionFee: (rules['auctionEntryFeeCoins'] as num?)?.toInt(),
          standardAdCost: (rules['standardAdCostCoins'] as num?)?.toInt(),
          featuredAdCost: (rules['featuredAdCostCoins'] as num?)?.toInt(),
          adDays: (rules['adDurationDays'] as num?)?.toInt(),
          featuredDays: (rules['featuredDurationDays'] as num?)?.toInt(),
          bumpCost: (rules['bumpCostCoins'] as num?)?.toInt(),
        );
        coinPriceHalalas = (rules['coinPriceHalalas'] as num?)?.toInt() ?? coinPriceHalalas;
        customMinCoins = (rules['customMinCoins'] as num?)?.toInt() ?? customMinCoins;
        customMaxCoins = (rules['customMaxCoins'] as num?)?.toInt() ?? customMaxCoins;
        nameChangeCostCoins = (rules['nameChangeCostCoins'] as num?)?.toInt() ?? nameChangeCostCoins;
        chatMediaCostCoins = (rules['chatMediaCostCoins'] as num?)?.toInt() ?? chatMediaCostCoins;
      }
      final next = parsePackagesFromServer(data['packages']);
      if (next.isNotEmpty) {
        packages
          ..clear()
          ..addAll(next);
      }
      applyRemoteConfig(data, notify: false);
      _remoteConfigJson = jsonEncode({
        for (final k in _cachedConfigKeys)
          if (data[k] != null) k: data[k],
      });
      lastSyncAt = DateTime.now();
      lastBackendError = null;
      notifyListeners();
      return true;
    } catch (e) {
      if (silent) return false;
      lastBackendError = friendlyError(e);
      notifyListeners();
      return false;
    } finally {
      _configSyncing = false;
    }
  }

  /// ما يُحفظ على الجهاز من `/api/config` ليعمل التطبيق بآخر إعدادات الإدارة دون اتصال.
  static const _cachedConfigKeys = [
    'appConfig', 'appearance', 'content', 'control', 'messages', 'ambience', 'appPermissions', 'themes', 'push', 'country', 'viewing', //
  ];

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

  // ─────────────── إعدادات الإدارة القادمة من السيرفر ───────────────
  bool enableShipping = true;
  // تشغيل وإيقاف الخصائص من تطبيق الإدارة.
  bool enableJobs = true;
  bool enableCandidates = true;
  int maxCvsPerUser = 5;
  bool enableRides = true;
  bool enableParcels = true;
  bool enablePokes = true;
  bool enableDirectChats = true;
  bool enableFriendRequests = true;
  bool enableIdStore = true;
  bool enableCosmeticStore = true;
  bool enableComments = true;
  bool enableReactions = true;

  /// هل القسم أو الشاشة مشغّلة؟ ما توقفه الإدارة من «مركز التحكم» يختفي من كل مكان يوصل إليه.
  /// المعرّفات: شاشات `openAppScreen` ومعها عناصر الشريط و«حسابي».
  bool screenOn(String id) => switch (id) {
        'auctions' => enableAuctions,
        'jobs' || 'cvs' => enableJobs,
        'rides' => ridesOn,
        // من له طلب جارٍ يبقى قادراً على متابعته وإلغائه حتى ينتهي.
        'shipping' => ridesOn || shippingRequests.any((r) => r.isOpen),
        'coins' => canTopUp,
        'store' || 'cosmetics' => enableCosmeticStore,
        'kyc' => kycEnabled,
        'debts' => setting('store.debtsOn', true),
        'finance' => setting('store.invoicesOn', true),
        // زر الوسط يتبع القسم المفتوح. خدمات القسم ووظائفه لا تظهر أصلاً إن أُوقفت.
        'add' => switch (main?.kind) { 'services' => true, 'jobs' => may('postJob'), _ => canPublish },
        'add_listing' => canPublish,
        'business' => may('becomePartner') || partnerStatus != 'none',
        _ => true,
      };
  /// هل الإجراء مشغّل من الإدارة («من يستطيع ماذا»)؟ شرط التوثيق يفرضه الخادم برسالة توضحه.
  bool may(String action) => setting('act.$action', 'everyone') != 'off';
  bool get canPublish => may('publish') || publishKinds(this).isNotEmpty;
  /// خدمات (`s:`) وأنواع وظائف (`j:`) أخفتها الإدارة عن دولة المستخدم أو حسابه.
  Set<String> hiddenItems = const {};
  List<String> get rideServices => [
        if (enableShipping && enableRides) 'ride',
        if (enableShipping && enableParcels) 'parcel',
        if (enableShipping)
          for (final s in const ['transport', 'flatbed'])
            if (!hiddenItems.contains('s:$s')) s,
      ];
  List<String> get jobKinds => [
        for (final k in const ['offer', 'seeker'])
          if (enableJobs && !hiddenItems.contains('j:$k') && (k == 'offer' || shows('jobs.seekers'))) k,
      ];

  String _mainId = '';
  String _subItem = '';

  /// بحث زر الوسط عن سائق، ما دام نموذج الطلب ظاهراً في الرئيسية.
  Future<void> Function()? rideSearch;

  /// الأقسام الرئيسية الظاهرة وفيها ما هو مشغّل فقط. فارغة إن أخفتها الإدارة أو بقي منها واحد: تعرض الرئيسية الأقسام الفرعية وحدها.
  List<MainSection> get mains {
    if (!control.visibleIds('home.sections').contains('mains')) return const [];
    final cats = [for (final c in shownCategories) c.id];
    final placed = {for (final m in control.mainSections) if (m.kind == 'market') ...m.items};
    // قسم سوق لم يوضع في أي رئيسي يظهر في الأول، فلا يضيع.
    var loose = [for (final id in cats) if (!placed.contains(id)) id];
    final out = <MainSection>[];
    for (final m in control.mainSections) {
      final on = switch (m.kind) {
        'market' => [...m.items.where(cats.contains), ...loose],
        'services' => [...m.items.where(rideServices.contains)],
        _ => [...m.items.where(jobKinds.contains)],
      };
      if (m.kind == 'market') loose = const [];
      if (on.isNotEmpty) out.add(m.having(on));
    }
    return out.length < 2 ? const [] : out;
  }

  MainSection? get main {
    final all = mains;
    return all.where((m) => m.id == _mainId).firstOrNull ?? all.firstOrNull;
  }

  PublishRules publishRules(String category) => control.publishRules(category);

  void setMain(String id) {
    if (main?.id == id) return;
    _mainId = id;
    catId = 'all';
    pickedStore = null;
    clearStores();
    scheduleSearch();
    notifyListeners();
  }

  /// الفرعي المختار في قسم خدمات أو وظائف، وهو ما يطلبه زر الوسط.
  String subItemOf(MainSection m) => m.items.contains(_subItem) ? _subItem : m.items.first;
  void setSubItem(String id) {
    _subItem = id;
    notifyListeners();
  }

  /// صاحب متجر معتمد: يدير أصنافه من «إدارة المتجر».
  bool get hasStore => !isGuest && partnerStatus == 'approved' && partnerType != 'driver';

  /// طرق الدفع المفعّلة في دولته: coins وorders وrides.
  List<PaymentMethod> payMethods(String use) => [for (final m in control.paymentMethods) if (m.uses.contains(use)) m];
  bool get paypalOn => enablePayPal && payMethods('coins').any((m) => m.kind == 'paypal');
  bool get canTopUp => paypalOn || payMethods('coins').any((m) => const ['transfer', 'support'].contains(m.kind));

  /// ما يُختار مبدئياً: النقد إن كان متاحاً.
  String firstPay(String use) => (payMethods(use).where((m) => m.kind == 'cash').firstOrNull ?? payMethods(use).firstOrNull)?.id ?? '';

  bool get ridesOn => enableShipping && (enableRides || enableParcels);

  /// عناصر الترتيب الظاهرة بعد استبعاد الأقسام الموقوفة.
  List<String> layoutIds(String layout) => [
        for (final id in control.visibleIds(layout))
          if (screenOn(id)) id,
      ];

  /// هل وجهة بنر أو مربع أو نافذة متاحة الآن؟
  bool linkOn(String type, String link) => switch (type) {
        'screen' => screenOn(link),
        'category' => categoryOn(link),
        _ => true,
      };
  bool categoryOn(String id) => (id != 'auctions' || enableAuctions) && (!isRentalCategory(id) || enableRentals);
  bool isRentalCategory(String id) => id == 'rentals' || categories.any((c) => c.id == id && c.rental);
  List<CategoryItem> get shownCategories => [for (final c in categories) if (categoryOn(c.id)) c];
  int jobPostCostCoins = 0;
  int rideSearchTimeoutSec = 180;
  bool themeChosenByUser = false;

  /// التحكم الموحّد من الإدارة: إعدادات ونصوص وترتيب وقوائم.
  RemoteControl control = const RemoteControl();
  bool allowUserThemeChange = true;
  String maintenanceMessage = '';
  // الإصدارات: الأحدث والأقل المسموح، ورابط التحديث ورسالته (من تطبيق الإدارة).
  int latestBuild = 0;
  int minBuild = 0;
  String updateUrl = '';
  String updateMessage = '';
  String updateTitle = '';
  String releaseNotes = '';
  String latestVersionName = '';
  /// الخلفيات الحية (موسيقى/فيديو/تأثيرات) وأذونات الجهاز من الإدارة.
  Map<String, dynamic> ambienceCfg = const {};
  Map<String, dynamic> appPermissionsCfg = const {};
  /// نسخة قديمة أقل من المسموح: يجب التحديث للمتابعة.
  bool get updateRequired => appBuild > 0 && minBuild > 0 && appBuild < minBuild;
  /// يوجد تحديث أحدث (اختياري).
  bool get updateAvailable => appBuild > 0 && latestBuild > appBuild;
  String get updateLink =>
      updateUrl.isNotEmpty ? updateUrl : '${publicBase(api.baseUrl)}/download';
  String announcement = '';
  String backgroundStyle = 'gradient';
  String backgroundImageUrl = '';
  double glassOpacity = 0.72;
  double get blurSigma => glassBlur;
  set blurSigma(double v) => glassBlur = v;
  /// قوة الضبابية الحالية لكل الألواح الزجاجية (يقرؤها GlassBox وGlassBar بلا تمرير الحالة).
  static double glassBlur = 14;
  bool homeBannerActive = true;
  List<HomeBanner> homeBanners = const [];

  // نصوص وأقسام الواجهة من لوحة الإدارة.
  Map<String, String> uiTexts = const {};
  Set<String> uiHidden = const {};
  String tx(String key, String fallback) {
    final v = uiTexts[key];
    return v == null || v.trim().isEmpty ? fallback : v;
  }

  bool shows(String section) => !uiHidden.contains(section);

  /// طلب فتح تبويب من الشريط السفلي بمعرّفه (من إشعار منبثق مثلاً)، تنفّذه [MainShell].
  final ValueNotifier<String?> tabRequest = ValueNotifier(null);
  void openTab(String id) {
    tabRequest.value = null;
    tabRequest.value = id;
  }
  int bannerIntervalSec = 5;
  String categoryIconShape = 'rounded';
  String homeBannerBadge = 'عروض مميزة اليوم';
  String homeBannerTitle =
      'اكتشف أفضل الصفقات والمزادات الموثوقة في الرياض وجدة والقصيم';
  String homeBannerImageUrl = '';
  String loginBackgroundUrl = '';

  // هوية التطبيق من لوحة الإدارة.
  String appName = 'حراج السعودية';
  String appTagline = 'بيع واشترِ بثقة';
  String logoUrl = '';
  Color? brandPrimary;
  Color? brandAccent;
  /// من استوديو التصميم: ألوان دقيقة لكل عنصر، وخلفيات (لون/تدرج/صورة) للعناصر.
  Map<String, Color> colorOverrides = const {};
  Map<String, SurfaceSpec> surfaces = const {};
  String buttonStyle = 'filled';
  double buttonRadius = 14;
  double cardRadius = 18;
  double fontScale = 1;
  // أبعاد التصميم من تطبيق الإدارة.
  double navBarHeight = 60;
  double navIconSize = 22;
  bool navColorful = true;
  double addButtonSize = 74;
  double profileCoverHeight = 240;
  double profileAvatarRadius = 52;
  double profileStatsScale = 0.9;
  String profileTileStyle = 'color';
  double profileTileAspect = 1.6;
  int profileTileColumns = 3;
  Map<String, String> profileTileImages = const {};
  double categoryIconSize = 74;
  double bannerHeight = 180;
  // تخطيط الرئيسية من استوديو التصميم.
  bool homePinnedTop = true;
  double homeGap = 10;
  double homeSideMargin = 12;
  double topBarHeight = 54;
  double homeSearchPadding = 14;
  double homeSearchRadius = 26;
  double bannerRadius = 22;
  double bannerOpacity = 1;
  double categorySpacing = 2;
  double categoryPanelPadding = 8;
  double categoryPanelRadius = 22;
  // بطاقات الإعلانات.
  /// شريحة مختصرة (الافتراضي) أو صورة كبيرة.
  bool listingCardLarge = false;
  double listingImageHeight = 200;
  double listingCardRadius = 20;
  double listingCardSpacing = 10;
  double listingTitleSize = 15.5;
  bool listingShowSeller = true;
  bool listingShowStats = true;
  bool listingShowDistance = true;
  // شاشة الدخول (من تطبيق الإدارة).
  double loginFieldFontSize = 15.5;
  double loginLabelFontSize = 13.5;
  String loginFontWeight = 'bold';
  Color loginFieldTextColor = const Color(0xFF0F172A);
  Color? loginLabelColor;
  double loginFieldRadius = 14;
  double loginFieldHeight = 12;
  double loginButtonHeight = 46;
  Color? loginButtonColor;
  double loginCardOpacity = 0.2;
  Color? loginCardBorderColor;
  double loginTabsWidth = 300;

  FontWeight get loginWeight => switch (loginFontWeight) {
        'normal' => FontWeight.w500,
        'black' => FontWeight.w900,
        _ => FontWeight.w700,
      };

  static Color? _hexColor(Object? v) {
    final t = v?.toString() ?? '';
    if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(t)) return null;
    return Color(int.parse('FF${t.substring(1)}', radix: 16));
  }
  String supportPhone = '';
  String supportWhatsapp = '';
  String termsUrl = '';
  String? _remoteConfigJson;
  String _loginImageOverride = '';

  // قواعد وسائط الإعلان من الإدارة.
  int minPhotos = 4;
  int maxPhotos = 10;
  String videoMode = 'required'; // required | optional | off
  int maxVideoMB = 25;
  int maxVideoSeconds = 60;

  // قواعد التوثيق من الإدارة.
  bool kycEnabled = true;
  String kycDocumentPhoto = 'required';
  String kycSelfieVideo = 'optional';

  static const Map<String, IconData> categoryIcons = {
    'chair': Icons.chair_rounded,
    'apartment': Icons.apartment_rounded,
    'car': Icons.directions_car_rounded,
    'phone': Icons.smartphone_rounded,
    'gavel': Icons.gavel_rounded,
    'label': Icons.label_rounded,
    'home': Icons.home_rounded,
    'pets': Icons.pets_rounded,
    'sports': Icons.sports_soccer_rounded,
    'computer': Icons.computer_rounded,
    'tools': Icons.handyman_rounded,
    'fashion': Icons.checkroom_rounded,
    'baby': Icons.child_friendly_rounded,
    'game': Icons.sports_esports_rounded,
    'camera': Icons.photo_camera_rounded,
    'gift': Icons.card_giftcard_rounded,
    'food': Icons.restaurant_rounded,
    'shawarma': Icons.kebab_dining_rounded,
    'pizza': Icons.local_pizza_rounded,
    'pastry': Icons.bakery_dining_rounded,
    'dessert': Icons.cake_rounded,
    'juice': Icons.local_drink_rounded,
    'cart': Icons.shopping_cart_rounded,
    'store': Icons.store_rounded,
    'business': Icons.business_center_rounded,
    'jobs': Icons.work_rounded,
    'rides': Icons.local_taxi_rounded,
    'parcel': Icons.inventory_2_rounded,
    'truck': Icons.local_shipping_rounded,
  };

  static String _httpsOrEmpty(Object? value) {
    final v = value?.toString().trim() ?? '';
    return v.startsWith('https://') ? v : '';
  }

  /// هذه حالة معاينة داخل الإدارة وليست التطبيق نفسه، وقيمتها العنصر الذي يُعدَّل الآن.
  @override
  String? previewFocus;

  /// آخر إعدادات وصلت من السيرفر (أساس المعاينة في وضع التحرير المباشر).
  Map<String, dynamic> lastRemoteConfig = const {};

  /// وضع التحرير المباشر: يعرض التعديلات فوراً قبل حفظها.
  void previewRemote({Map<String, dynamic>? appearance, Map<String, dynamic>? ui, List<dynamic>? categories}) {
    final base = Map<String, dynamic>.from(lastRemoteConfig);
    if (appearance != null) base['appearance'] = appearance;
    if (ui != null || categories != null) {
      final content = Map<String, dynamic>.from((base['content'] as Map?) ?? const {});
      if (ui != null) content['ui'] = ui;
      if (categories != null) content['categories'] = categories;
      base['content'] = content;
    }
    applyRemoteConfig(base, preview: true);
  }

  /// يلغي المعاينة ويعيد آخر إعدادات محفوظة.
  void revertPreview() {
    if (lastRemoteConfig.isNotEmpty) applyRemoteConfig(lastRemoteConfig, preview: true);
  }

  /// يطبّق إعدادات الإدارة (الخدمات، المظهر، المحتوى) القادمة من /api/config.
  void applyRemoteConfig(Map<String, dynamic> data, {bool notify = true, bool preview = false}) {
    if (!preview) lastRemoteConfig = data;
    final scope = sectionFilters.toString();
    if (data.containsKey('messages')) AppMessages.apply(data['messages']);
    // خادم أقدم بلا هذا الحقل، أو تحكم أُعيد للافتراضي: نعود لقيم التطبيق.
    if (!preview) RemoteControl.current = control = RemoteControl.fromJson(data['control']);
    AppSounds.configure(data['sounds']);
    if (!preview && previewFocus == null && PushService.instance.applyConfig(data['push'])) unawaited(syncPush());
    if (!preview) ThemeLibrary.apply(data['themes'], base: paypalBackendUrl);
    if (data['ambience'] is Map) ambienceCfg = Map<String, dynamic>.from(data['ambience'] as Map);
    if (data['appPermissions'] is Map) appPermissionsCfg = Map<String, dynamic>.from(data['appPermissions'] as Map);
    if (data['viewing'] case final Map v when !preview) {
      countryChoices = [for (final x in v['choices'] as List? ?? const []) '$x'];
      viewing = '${v['view'] ?? 'ALL'}';
      // سحبت الإدارة رؤية الدولة المختارة: يعود لما يراه الآن.
      if (viewCountry.isNotEmpty && viewCountry != viewing) viewCountry = '';
    }
    final land = data['country'];
    countryBlocked = land is Map && land['blocked'] == true;
    countryMessage = land is Map ? '${land['message'] ?? ''}' : '';
    final cfg = data['appConfig'];
    if (cfg is Map) {
      bool flag(String key, bool current) {
        final v = cfg[key];
        return v is bool ? v : current;
      }

      enableAuctions = flag('enableAuctions', enableAuctions);
      enableRentals = flag('enableRentals', enableRentals);
      enablePayPal = flag('enablePayPal', enablePayPal);
      paypalPrefill = flag('paypalPrefill', paypalPrefill);
      enableShipping = flag('enableShipping', enableShipping);
      requireKycToBid = flag('requireKycToBid', requireKycToBid);
      maintenanceMode = flag('maintenanceMode', maintenanceMode);
      enableJobs = flag('enableJobs', enableJobs);
      hiddenItems = {for (final x in cfg['hiddenItems'] as List? ?? const []) '$x'};
      enableCandidates = flag('enableCandidates', enableCandidates);
      maxCvsPerUser = (cfg['maxCvsPerUser'] as num?)?.toInt() ?? maxCvsPerUser;
      enableRides = flag('enableRides', enableRides);
      enableParcels = flag('enableParcels', enableParcels);
      enablePokes = flag('enablePokes', enablePokes);
      enableDirectChats = flag('enableDirectChats', enableDirectChats);
      enableFriendRequests = flag('enableFriendRequests', enableFriendRequests);
      enableIdStore = flag('enableIdStore', enableIdStore);
      enableCosmeticStore = flag('enableCosmeticStore', enableCosmeticStore);
      enableComments = flag('enableComments', enableComments);
      enableReactions = flag('enableReactions', enableReactions);
      int intOf(String key, int current) => (cfg[key] as num?)?.toInt() ?? current;
      jobPostCostCoins = intOf('jobPostCostCoins', jobPostCostCoins);
      rideSearchTimeoutSec = intOf('rideSearchTimeoutSec', rideSearchTimeoutSec);
      minPhotos = intOf('minPhotos', minPhotos);
      maxPhotos = intOf('maxPhotos', maxPhotos);
      maxVideoMB = intOf('maxVideoMB', maxVideoMB);
      maxVideoSeconds = intOf('maxVideoSeconds', maxVideoSeconds);
      if (cfg['passwordLogin'] is bool) passwordLogin = cfg['passwordLogin'] as bool;
      if (cfg['notificationSound'] is bool) notifySound = cfg['notificationSound'] as bool;
      if (cfg['listingsPaid'] is bool) listingsPaid = cfg['listingsPaid'] as bool;
      if (cfg['enableLiveTracking'] is bool) {
        enableLiveTracking = cfg['enableLiveTracking'] as bool;
        if (!enableLiveTracking && liveTracking) unawaited(stopLiveTracking());
      }
      if (cfg['kycEnabled'] is bool) kycEnabled = cfg['kycEnabled'] as bool;
      String mode(Object? v, String current) =>
          (v == 'required' || v == 'optional' || v == 'off') ? v as String : current;
      kycDocumentPhoto = mode(cfg['kycDocumentPhoto'], kycDocumentPhoto);
      kycSelfieVideo = mode(cfg['kycSelfieVideo'], kycSelfieVideo);
      final vm = cfg['videoMode'];
      if (vm == 'required' || vm == 'optional' || vm == 'off') videoMode = vm as String;
      maintenanceMessage = cfg['maintenanceMessage']?.toString() ?? '';
      latestBuild = intOf('latestBuild', latestBuild);
      minBuild = intOf('minBuild', minBuild);
      updateUrl = _httpsOrEmpty(cfg['updateUrl']);
      updateMessage = cfg['updateMessage']?.toString() ?? '';
      updateTitle = cfg['updateTitle']?.toString() ?? '';
      releaseNotes = cfg['releaseNotes']?.toString() ?? '';
      latestVersionName = cfg['latestVersionName']?.toString() ?? '';
      announcement = cfg['announcement']?.toString() ?? '';
    }

    LauncherLook.wanted = LauncherLook.parse(data['launcher']);
    final look = data['appearance'];
    if (look is Map) {
      allowUserThemeChange = look['allowUserThemeChange'] != false;
      final bg = look['backgroundStyle'];
      backgroundStyle =
          (bg == 'gradient' || bg == 'image' || bg == 'plain') ? bg as String : 'gradient';
      backgroundImageUrl = _httpsOrEmpty(look['backgroundImageUrl']);
      final opacity = look['glassOpacity'];
      if (opacity is num) glassOpacity = opacity.toDouble().clamp(0.1, 1.0);
      final blur = look['blurSigma'];
      if (blur is num) blurSigma = blur.toDouble().clamp(0.0, 40.0);
      final name = look['appName']?.toString().trim() ?? '';
      if (name.isNotEmpty) appName = name;
      if (look['tagline'] is String) appTagline = look['tagline'] as String;
      logoUrl = _httpsOrEmpty(look['logoUrl']);
      brandPrimary = _hexColor(look['primaryColor']);
      brandAccent = _hexColor(look['accentColor']);
      final co = look['colorOverrides'];
      colorOverrides = {
        if (co is Map)
          for (final e in co.entries)
            if (_hexColor(e.value) != null) e.key.toString(): _hexColor(e.value)!,
      };
      surfaces = SurfaceSpec.mapFrom(look['surfaces']);
      final bs = look['buttonStyle'];
      buttonStyle = (bs == 'soft' || bs == 'outlined') ? bs as String : 'filled';
      final br = look['buttonRadius'];
      if (br is num) buttonRadius = br.toDouble().clamp(0.0, 60.0);
      final cr = look['cardRadius'];
      if (cr is num) cardRadius = cr.toDouble().clamp(0.0, 60.0);
      final fs = look['fontScale'];
      if (fs is num) fontScale = fs.toDouble().clamp(0.7, 1.6);
      FineLook.current = FineLook.parse(look['fine']);
      typography = TypographySpec.fromLook(Map<String, dynamic>.from(look));
      TypographySpec.current = typography;
      double dim(String k, double cur, double lo, double hi) {
        final v = look[k];
        return v is num ? v.toDouble().clamp(lo, hi) : cur;
      }
      // الحدود نفسها في مخطط استوديو التصميم على السيرفر.
      navBarHeight = dim('navBarHeight', navBarHeight, 40, 110);
      navIconSize = dim('navIconSize', navIconSize, 12, 48);
      addButtonSize = dim('addButtonSize', addButtonSize, 36, 110);
      profileCoverHeight = dim('profileCoverHeight', profileCoverHeight, 100, 420);
      profileAvatarRadius = dim('profileAvatarRadius', profileAvatarRadius, 24, 96);
      profileStatsScale = dim('profileStatsScale', profileStatsScale, 0.6, 1.6);
      profileTileAspect = dim('profileTileAspect', profileTileAspect, 0.8, 3);
      profileTileColumns = dim('profileTileColumns', profileTileColumns.toDouble(), 1, 5).round();
      categoryIconSize = dim('categoryIconSize', categoryIconSize, 40, 140);
      bannerHeight = dim('bannerHeight', bannerHeight, 60, 360);
      homeGap = dim('homeGap', homeGap, 0, 40);
      homeSideMargin = dim('homeSideMargin', homeSideMargin, 0, 40);
      topBarHeight = dim('topBarHeight', topBarHeight, 52, 110);
      homeSearchPadding = dim('homeSearchPadding', homeSearchPadding, 4, 32);
      homeSearchRadius = dim('homeSearchRadius', homeSearchRadius, 0, 40);
      bannerRadius = dim('bannerRadius', bannerRadius, 0, 40);
      bannerOpacity = dim('bannerOpacity', bannerOpacity, 0.2, 1);
      categorySpacing = dim('categorySpacing', categorySpacing, 0, 30);
      categoryPanelPadding = dim('categoryPanelPadding', categoryPanelPadding, 0, 24);
      categoryPanelRadius = dim('categoryPanelRadius', categoryPanelRadius, 0, 40);
      if (look['homePinnedTop'] is bool) homePinnedTop = look['homePinnedTop'] as bool;
      listingCardLarge = look['listingCardStyle'] == 'large';
      AppIcon.colorful = look['iconStyle'] == 'color';
      final icons = look['appIcons'];
      AppIcon.custom = {
        if (icons is Map)
          for (final group in icons.values)
            if (group is Map)
              for (final e in group.entries)
                if (_httpsOrEmpty(e.value).isNotEmpty) e.key.toString(): _httpsOrEmpty(e.value),
      };
      Icon.custom = {
        for (final e in AppIcon.custom.entries)
          if (e.key.startsWith('g_')) e.key: e.value,
      };
      listingImageHeight = dim('listingImageHeight', listingImageHeight, 120, 320);
      listingCardRadius = dim('listingCardRadius', listingCardRadius, 0, 36);
      listingCardSpacing = dim('listingCardSpacing', listingCardSpacing, 4, 30);
      listingTitleSize = dim('listingTitleSize', listingTitleSize, 12, 22);
      if (look['listingShowSeller'] is bool) listingShowSeller = look['listingShowSeller'] as bool;
      if (look['listingShowStats'] is bool) listingShowStats = look['listingShowStats'] as bool;
      if (look['listingShowDistance'] is bool) listingShowDistance = look['listingShowDistance'] as bool;
      loginFieldFontSize = dim('loginFieldFontSize', loginFieldFontSize, 10, 28);
      loginLabelFontSize = dim('loginLabelFontSize', loginLabelFontSize, 9, 24);
      loginFieldRadius = dim('loginFieldRadius', loginFieldRadius, 0, 40);
      loginFieldHeight = dim('loginFieldHeight', loginFieldHeight, 4, 28);
      loginButtonHeight = dim('loginButtonHeight', loginButtonHeight, 32, 80);
      loginCardOpacity = dim('loginCardOpacity', loginCardOpacity, 0, 1);
      loginTabsWidth = dim('loginTabsWidth', loginTabsWidth, 180, 520);
      final lw = look['loginFontWeight'];
      if (lw == 'normal' || lw == 'bold' || lw == 'black') loginFontWeight = lw as String;
      loginFieldTextColor = _hexColor(look['loginFieldTextColor']) ?? const Color(0xFF0F172A);
      loginLabelColor = _hexColor(look['loginLabelColor']);
      loginButtonColor = _hexColor(look['loginButtonColor']);
      loginCardBorderColor = _hexColor(look['loginCardBorderColor']);
      if (look['navColorful'] is bool) navColorful = look['navColorful'] as bool;
      if (look['profileTileStyle'] == 'photo' || look['profileTileStyle'] == 'color') {
        profileTileStyle = look['profileTileStyle'] as String;
      }
      final ti = look['profileTileImages'];
      if (ti is Map) {
        profileTileImages = {
          for (final e in ti.entries)
            if (e.value is String && (e.value as String).startsWith('https://')) e.key.toString(): e.value as String,
        };
      }
      _loginImageOverride = _httpsOrEmpty(look['loginImageUrl']);
      if (!allowUserThemeChange || !themeChosenByUser) {
        _applyDefaultTheme(look);
      }
    }

    final content = data['content'];
    if (content is Map) {
      final cats = content['categories'];
      if (cats is List) {
        final next = <CategoryItem>[];
        for (final c in cats) {
          if (c is! Map || c['active'] == false) continue;
          final id = c['id']?.toString() ?? '';
          final name = c['name']?.toString() ?? '';
          if (id.isEmpty || name.isEmpty || next.any((x) => x.id == id)) continue;
          next.add(CategoryItem(
            id,
            name,
            categoryIcons[c['icon']] ?? Icons.label_rounded,
            iconUrl: _httpsOrEmpty(c['iconUrl']),
            rental: c['rental'] == true || id == 'rentals',
          ));
        }
        if (next.isNotEmpty) {
          categories
            ..clear()
            ..addAll(next);
          if (catId != 'all' && !categories.any((c) => c.id == catId)) {
            catId = 'all';
          }
        }
      }
      final ui = content['ui'];
      if (ui is Map) {
        final t = ui['texts'];
        uiTexts = t is Map ? {for (final e in t.entries) e.key.toString(): e.value.toString()} : const {};
        final h = ui['hidden'];
        uiHidden = h is List ? h.map((e) => e.toString()).toSet() : const {};
      }
      final shape = content['categoryIconShape'];
      if (shape == 'circle' || shape == 'rounded' || shape == 'square') categoryIconShape = shape as String;
      final interval = content['bannerIntervalSec'];
      if (interval is num) bannerIntervalSec = interval.toInt().clamp(2, 30);
      final slides = content['banners'];
      homeBanners = slides is List ? slides.map(HomeBanner.fromJson).whereType<HomeBanner>().toList() : const [];
      final banner = content['homeBanner'];
      if (banner is Map) {
        homeBannerActive = banner['active'] != false;
        final badge = banner['badge']?.toString().trim() ?? '';
        final title = banner['title']?.toString().trim() ?? '';
        homeBannerBadge = badge;
        if (title.isNotEmpty) homeBannerTitle = title;
        homeBannerImageUrl = _httpsOrEmpty(banner['imageUrl']);
      }
      loginBackgroundUrl = _httpsOrEmpty(content['loginBackgroundUrl']);
      if (_loginImageOverride.isNotEmpty) loginBackgroundUrl = _loginImageOverride;
      supportPhone = content['supportPhone']?.toString() ?? '';
      supportWhatsapp = content['supportWhatsapp']?.toString() ?? '';
      termsUrl = _httpsOrEmpty(content['termsUrl']);
    }
    // تغيرت الأقسام الرئيسية: نتائجها تُطلب من جديد.
    if (!preview && scope != sectionFilters.toString()) scheduleSearch();
    if (notify) notifyListeners();
  }

  // ─────────────── مزامنة الطلبات والمحفظة مع السيرفر ───────────────

  bool get canSyncWithServer =>
      paypalBackendUrl.isNotEmpty &&
      phoneVerified &&
      (sessionToken?.isNotEmpty ?? false);

  Future<void> _pushRequest(String kind, Map<String, dynamic> body) async {
    if (!canSyncWithServer) return;
    try {
      final data = await api.post('/api/requests/$kind', body);
      final raw = data['request'];
      if (raw is Map<String, dynamic>) applyRequestUpdate(kind, raw);
    } on ApiException catch (e) {
      _handleSessionError(e);
    } catch (_) {
      // يُعاد الإرسال تلقائياً في المزامنة القادمة.
    }
  }

  Future<void> _cancelOnServer(String kind, String id) async {
    if (!canSyncWithServer) return;
    try {
      await api.post('/api/requests/$kind/${Uri.encodeComponent(id)}/cancel', {});
    } on ApiException catch (e) {
      _handleSessionError(e);
    } catch (_) {}
  }

  void _handleSessionError(ApiException e) {
    if (e.code == ApiErrorCodes.countryBlocked) {
      countryBlocked = true;
      countryMessage = e.message;
      notifyListeners();
    }
    if (e.code == ApiErrorCodes.sessionExpired ||
        e.code == ApiErrorCodes.userBanned) {
      lastBackendError = e.message;
      phoneVerified = false;
      sessionToken = null;
      verifiedUserId = null;
      if (e.code == ApiErrorCodes.userBanned) {
        isLoggedIn = false;
        isGuest = false;
      }
      notifyListeners();
    }
  }

  /// يدمج تحديث طلب قادم من السيرفر (الحالة، السائق، التكلفة النهائية، ملاحظة الإدارة).
  bool applyRequestUpdate(String kind, Map<String, dynamic> raw) {
    final id = raw['id']?.toString() ?? '';
    if (id.isEmpty) return false;
    var changed = false;
    if (kind == 'purchase') {
      final local = purchaseRequests.where((r) => r.id == id);
      if (local.isNotEmpty) {
        changed = local.first.applyServer(raw);
      } else {
        final created = PurchaseRequest.fromJson(raw);
        if (created != null) {
          created.synced = true;
          purchaseRequests.add(created);
          purchaseRequests.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          changed = true;
        }
      }
    } else if (kind == 'shipping') {
      final local = shippingRequests.where((r) => r.id == id);
      if (local.isNotEmpty) {
        changed = local.first.applyServer(raw);
      } else {
        final created = ShippingRequest.fromJson(raw);
        if (created != null) {
          created.synced = true;
          shippingRequests.add(created);
          shippingRequests.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          changed = true;
        }
      }
    }
    if (changed) notifyListeners();
    return changed;
  }

  /// يطبّق محفظة السيرفر: الرصيد الحقيقي وسجل العمليات.
  void applyWallet(Map<String, dynamic> data) {
    final balance = (data['balance'] as num?)?.toInt();
    if (balance != null) goldCoins = balance < 0 ? 0 : balance;
    final txs = data['transactions'];
    if (txs is List) {
      coinGrants
        ..clear()
        ..addAll(txs.whereType<Map>().map((t) {
          final type = t['type']?.toString() ?? '';
          final coins = (t['coins'] as num?)?.toInt().abs() ?? 0;
          final negative = type == 'SPEND' || type == 'ADMIN_DEDUCT' || type == 'REVOKE';
          return CoinGrantItem(
            recipient: userName,
            amount: negative ? -coins : coins,
            reason: t['reason']?.toString() ??
                switch (type) {
                  'CREDIT' => 'شحن عبر PayPal',
                  'WELCOME' => 'هدية الترحيب',
                  'ADMIN_GRANT' => 'منحة من الإدارة',
                  'ADMIN_DEDUCT' => 'خصم من الإدارة',
                  _ => 'عملية',
                },
            balanceAfter: (t['balanceAfter'] as num?)?.toInt(),
            grantedAt: DateTime.tryParse(t['recordedAt']?.toString() ?? '')?.toLocal() ??
                DateTime.now(),
          );
        }).toList()
          ..sort((x, y) => y.grantedAt.compareTo(x.grantedAt)));
    }
    notifyListeners();
  }

  /// [silent]: للتحديث في الخلفية. الشاشات تمرر false ليصلها الخطأ وتعرضه.
  Future<void> refreshWallet({bool silent = true}) async {
    if (!canSyncWithServer) return;
    try {
      applyWallet(await api.get('/api/wallet'));
    } on ApiException catch (e) {
      _handleSessionError(e);
      if (!silent) rethrow;
    } catch (_) {
      if (!silent) rethrow;
    }
  }

  /// يرفع الطلبات غير المرسلة ثم يسحب حالاتها ومنح المحفظة.
  Future<bool> syncUserData() async {
    if (!canSyncWithServer) return false;
    if (mustChangePassword) await _fetchAuthStatus();
    if (mustChangePassword) return false;
    unawaited(loadGeo());
    try {
      for (final r in purchaseRequests
          .where((r) => !r.synced && r.status != PurchaseStatus.cancelled)
          .toList()) {
        await _pushRequest('purchase', r.toJson());
      }
      for (final r in shippingRequests
          .where((r) => !r.synced && r.status != ShippingStatus.cancelled)
          .toList()) {
        await _pushRequest('shipping', r.toJson());
      }
      if (!canSyncWithServer) return false;
      unawaited(fetchIncomingHandovers());
      final mine = await api.get('/api/requests/mine');
      for (final kind in const ['purchase', 'shipping']) {
        final list = mine[kind];
        if (list is! List) continue;
        for (final raw in list) {
          if (raw is Map<String, dynamic>) applyRequestUpdate(kind, raw);
        }
      }
      await refreshWallet();
      await Future.wait([fetchKyc(), fetchNotifications(), fetchChats(), fetchMyProfile(), _fetchAuthStatus(), fetchMyBadges()]);
      unawaited(reportDevice());
      unawaited(syncPush());
      unawaited(resumeLiveTrackingIfEnabled());
      lastSyncAt = DateTime.now();
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _handleSessionError(e);
      return false;
    } catch (_) {
      return false;
    }
  }

  /// طلبيات أنا بائعها أو مستلمها، ورمزي فيها.
  List<Map<String, dynamic>> incomingHandovers = const [];
  Future<void> fetchIncomingHandovers() async {
    if (!canSyncWithServer || previewFocus != null) return;
    try {
      final d = await api.get('/api/requests/incoming');
      incomingHandovers = [for (final x in (d['requests'] as List? ?? const [])) if (x is Map) Map<String, dynamic>.from(x)];
      notifyListeners();
    } catch (_) {
      // تبقى آخر قائمة، ويعيد السحب للتحديث المحاولة.
    }
  }

  // ───────────────────────── السوق الحقيقي ─────────────────────────
  /// التطبيق مربوط بسيرفر: البيانات كلها حقيقية من السيرفر.
  @override
  bool get liveMode => paypalBackendUrl.isNotEmpty;

  bool marketLoading = false;
  String? marketError;
  final List<ListingItem> _myServerListings = [];
  final List<ChatThread> chats = [];
  final List<AppNotification> notifications = [];
  KycInfo kyc = const KycInfo();
  DateTime? notificationsSeenAt;

  int get unreadChats => chats.fold(0, (sum, t) => sum + t.unread);
  int get unreadNotifications => notifications
      .where((n) => notificationsSeenAt == null || n.at.isAfter(notificationsSeenAt!))
      .length;

  void _requireLiveSession() {
    if (!canSyncWithServer) {
      throw const AppValidationException('وثّق رقم جوالك أولاً لإتمام هذه العملية.');
    }
  }

  static ListingItem? _listingFrom(Object? raw) => ListingItem.fromJson(raw);

  void _replaceListing(ListingItem next) {
    updateKnown(next);
    final i = listings.indexWhere((l) => l.id == next.id);
    if (i >= 0) {
      if (next.isActive) {
        listings[i] = next;
      } else {
        listings.removeAt(i);
      }
    } else if (next.isActive) {
      listings.insert(0, next);
    }
    final m = _myServerListings.indexWhere((l) => l.id == next.id);
    if (m >= 0) {
      _myServerListings[m] = next;
    } else if (next.createdByMe) {
      _myServerListings.insert(0, next);
    }
  }

  /// أحدث نسخة من الإعلان في الحالة (بعد أي تحديث من السيرفر).
  ListingItem resolveListing(ListingItem item) {
    for (final l in listings) {
      if (l.id == item.id) return l;
    }
    for (final l in _myServerListings) {
      if (l.id == item.id) return l;
    }
    return knownListing(item.id) ?? item;
  }

  void _applyBalance(Map<String, dynamic> data) {
    final b = (data['balance'] as num?)?.toInt();
    if (b != null) goldCoins = b;
  }

  /// تحديث رصيد العملات من رد أي عملية مدفوعة (نشر، تمييز، رفع).
  void applyCoinBalance(Map<String, dynamic> data) {
    final before = goldCoins;
    _applyBalance(data);
    if (goldCoins != before) notifyListeners();
  }

  /// يجلب أول دفعة من الإعلانات، ويعيد البحث الجاري إن وُجد (`core/listing_finder.dart`).
  Future<bool> fetchListings() async {
    if (!liveMode) return false;
    marketLoading = true;
    marketError = null;
    notifyListeners();
    try {
      await loadFeed();
      return true;
    } catch (e) {
      marketError = friendlyError(e);
      return false;
    } finally {
      marketLoading = false;
      notifyListeners();
    }
  }

  Future<void> fetchMyListings() async {
    if (!canSyncWithServer) return;
    try {
      final data = await api.get('/api/listings?mine=1&limit=60');
      final list = data['listings'];
      if (list is List) {
        _myServerListings
          ..clear()
          ..addAll(list.map(_listingFrom).whereType<ListingItem>());
        notifyListeners();
      }
    } on ApiException catch (e) {
      _handleSessionError(e);
    } catch (_) {}
  }

  Future<ListingItem?> fetchListing(String id) async {
    if (!liveMode) return null;
    final data = await api.get('/api/listings/${Uri.encodeComponent(id)}');
    final l = _listingFrom(data['listing']);
    if (l != null) {
      _replaceListing(l);
      notifyListeners();
    }
    return l;
  }

  /// نشر إعلان: على السيرفر في الوضع الحقيقي، ومحلياً في الوضع التجريبي.
  Future<ListingItem> publishListing({
    required String title,
    required String categoryId,
    required double priceSar,
    required String condition,
    required GeoPoint location,
    String description = '',
    String imageUrl = '',
    List<String> images = const [],
    String videoUrl = '',
    bool isAuction = false,
    bool isFeatured = false,
    String rentalPeriod = '',
    int auctionHours = 24,
    double minIncrement = 50,
    double? buyNowPrice,
    bool? hideBidders,
    int? featuredDays,
    String section = '',
    String region = '',
    String gov = '',
    String district = '',
    Map<String, Object> attributes = const {},
    StoreData? store,
    Map<String, dynamic>? menu, offer,
  }) async {
    if (!liveMode) {
      final ok = addListing(title, categoryId, priceSar, condition, isAuction,
          isFeatured, rentalPeriod,
          location: location,
          imageUrl: images.isNotEmpty ? images.first : imageUrl,
          description: description);
      if (!ok) {
        final need = isFeatured ? featuredAdCostCoins : standardAdCostCoins;
        throw AppValidationException(
            'رصيدك $goldCoins عملة ولا يكفي — تحتاج $need عملة للنشر');
      }
      return listings.first;
    }
    _requireLiveSession();
    final rules = publishRules(categoryId);
    final least = store?.limit('photos', 1) ?? min(rules.minPhotos ?? minPhotos, maxPhotos);
    if (images.length < least) {
      throw AppValidationException('أضف $least صور على الأقل للإعلان.');
    }
    if (store == null && (rules.video.isEmpty ? videoMode : rules.video) == 'required' && videoUrl.isEmpty) {
      throw const AppValidationException('أضف مقطع فيديو للإعلان.');
    }
    final data = await api.post('/api/listings', {
      'title': title,
      'description': description,
      'categoryId': categoryId,
      'priceSar': priceSar,
      'condition': condition,
      'location': location.toJson(),
      if (region.isNotEmpty) 'region': region,
      if (gov.isNotEmpty) 'gov': gov,
      if (district.isNotEmpty) 'district': district,
      if (imageUrl.isNotEmpty) 'imageUrl': imageUrl,
      'images': images,
      if (videoUrl.isNotEmpty) 'videoUrl': videoUrl,
      'isAuction': isAuction,
      'isRental': rentalPeriod.isNotEmpty || isRentalCategory(categoryId),
      if (rentalPeriod.isNotEmpty) 'rentalPeriod': rentalPeriod,
      'featured': isFeatured,
      if (isFeatured && featuredDays != null)
        ...featureBody(featuredDays, featureCost(featuredDays, base: featuredAdCostCoins, span: featuredDurationDays)),
      if (isAuction && hideBidders != null) 'hideBidders': hideBidders,
      if (isAuction) 'durationHours': auctionHours,
      if (isAuction) 'minIncrement': minIncrement,
      if (isAuction && buyNowPrice != null && buyNowPrice > 0) 'buyNowPrice': buyNowPrice,
      if (section.isNotEmpty) 'section': section,
      'attributes': attributes,
      if (store != null) 'storeId': store.ownerId,
      if (menu != null) 'menu': menu,
      ...?offer,
    });
    final l = _listingFrom(data['listing']);
    if (l == null) throw const ApiException('حدث خطأ غير متوقع. حاول مرة أخرى.');
    _applyBalance(data);
    if (store == null) userLocation = location;
    _replaceListing(l);
    notifyListeners();
    return l;
  }

  Future<void> _ownerAction(ListingItem item, String path, {Map<String, dynamic>? body, String method = 'POST'}) async {
    _requireLiveSession();
    final url = '/api/listings/${Uri.encodeComponent(item.id)}$path';
    final data = method == 'PATCH'
        ? await api.patch(url, body ?? {})
        : await api.post(url, body ?? {});
    final l = _listingFrom(data['listing']);
    _applyBalance(data);
    if (l != null) _replaceListing(l);
    notifyListeners();
  }

  /// رفع الإعلان لأعلى القائمة.
  Future<void> bumpMyListing(ListingItem item) async {
    if (!liveMode) {
      if (!bumpListing(item)) {
        throw AppValidationException('رصيدك لا يكفي — تحتاج $bumpCostCoins عملة');
      }
      return;
    }
    await _ownerAction(item, '/bump');
  }

  /// [body] من [confirmFeature]: الأيام والسعر الذي وافق عليه، أو فارغ للمدة الثابتة.
  Future<void> featureMyListing(ListingItem item, [Map<String, dynamic> body = const {}]) async {
    if (!liveMode) {
      if (!featureListing(item)) {
        throw AppValidationException('رصيدك لا يكفي — تحتاج $featuredAdCostCoins عملة');
      }
      return;
    }
    await _ownerAction(item, '/feature', body: body);
  }

  /// صاحب الإعلان يختار صورة الغلاف من صور إعلانه.
  Future<void> setListingCover(ListingItem item, String url) async {
    if (!item.gallery.contains(url)) throw const AppValidationException('اختر صورة من صور الإعلان');
    await _ownerAction(item, '', method: 'PATCH', body: {'coverUrl': url});
  }

  Future<void> markSold(ListingItem item) async {
    if (!liveMode) {
      dropListing(item.id);
      notifyListeners();
      return;
    }
    await _ownerAction(item, '', method: 'PATCH', body: {'status': 'sold'});
  }

  /// تعديل بيانات الإعلان (العنوان، السعر، الوصف، الحالة).
  Future<void> editMyListing(ListingItem item, Map<String, dynamic> changes) async {
    await _ownerAction(item, '', method: 'PATCH', body: changes);
  }

  /// إخفاء الإعلان مؤقتاً (لا يراه غيرك) أو إظهاره من جديد.
  Future<void> setListingPaused(ListingItem item, bool paused) async {
    await _ownerAction(item, '', method: 'PATCH', body: {'status': paused ? 'paused' : 'active'});
    if (paused) dropListing(item.id);
    notifyListeners();
  }

  /// رفع الإعلان للمزاد أو إلغاء المزاد (قبل أي مزايدة).
  Future<void> startListingAuction(ListingItem item, {required int hours, required int minIncrement, int? startPrice, int? buyNowPrice, bool? hideBidders}) async {
    await _ownerAction(item, '/auction', body: {
      if (hideBidders != null) 'hideBidders': hideBidders,
      'durationHours': hours,
      'minIncrement': minIncrement,
      if (startPrice != null) 'startPrice': startPrice,
      if (buyNowPrice != null && buyNowPrice > 0) 'buyNowPrice': buyNowPrice,
    });
  }

  /// صاحب المزاد يخفي أسماء المزايدين أو يظهرها.
  Future<void> setBiddersHidden(ListingItem item, bool hide) =>
      _ownerAction(item, '', method: 'PATCH', body: {'hideBidders': hide});

  Future<void> cancelListingAuction(ListingItem item) async {
    _requireLiveSession();
    final data = await api.delete('/api/listings/${Uri.encodeComponent(item.id)}/auction');
    final l = _listingFrom(data['listing']);
    if (l != null) _replaceListing(l);
    notifyListeners();
  }

  /// إجراءات المشرف على أي إعلان (إخفاء/إظهار/تمييز) عبر صلاحياته.
  Future<void> moderateListing(ListingItem item, Map<String, dynamic> body) async {
    _requireLiveSession();
    await api.patch('/api/admin/listings/${Uri.encodeComponent(item.id)}', body);
    if (body['status'] == 'hidden') dropListing(item.id);
    unawaited(fetchListings());
    notifyListeners();
  }

  /// المشرف بصلاحية «تعديل الإعلانات»: إلغاء مزاد أو حذف إعلان أي مستخدم.
  Future<void> moderatorCancelAuction(ListingItem item) async {
    _requireLiveSession();
    await api.delete('/api/admin/listings/${Uri.encodeComponent(item.id)}/auction');
    unawaited(fetchListings());
  }

  Future<void> moderatorDeleteListing(ListingItem item) async {
    _requireLiveSession();
    await api.delete('/api/admin/listings/${Uri.encodeComponent(item.id)}');
    dropListing(item.id);
    notifyListeners();
  }

  Future<void> deleteMyListing(ListingItem item) async {
    if (liveMode) {
      _requireLiveSession();
      await api.delete('/api/listings/${Uri.encodeComponent(item.id)}');
      _myServerListings.removeWhere((l) => l.id == item.id);
    }
    dropListing(item.id);
    notifyListeners();
  }

  // ─────────── المزايدة ───────────
  Future<List<BidView>> fetchBids(ListingItem item) async {
    if (!liveMode) return const [];
    final data = await api.get('/api/listings/${Uri.encodeComponent(item.id)}/bids');
    final list = data['bids'];
    return list is List ? list.map(BidView.fromJson).whereType<BidView>().toList() : const [];
  }

  Future<ListingItem> placeBidOn(ListingItem item, double amount) async {
    if (!liveMode) {
      throw const AppValidationException('المزايدة غير متاحة حالياً.');
    }
    _requireLiveSession();
    if (requireKycToBid && kyc.status != 'verified') {
      throw const AppValidationException('المزايدة تتطلب توثيق الهوية أولاً.');
    }
    final data = await api.post('/api/listings/${Uri.encodeComponent(item.id)}/bids', {'amount': amount});
    AppSounds.play('bidPlaced');
    final l = _listingFrom(data['listing']);
    _applyBalance(data);
    if (l == null) throw const ApiException('حدث خطأ غير متوقع. حاول مرة أخرى.');
    _replaceListing(l);
    notifyListeners();
    return l;
  }

  // ─────────── المحادثات ───────────
  Future<void> fetchChats({bool silent = true}) async {
    if (!canSyncWithServer) return;
    try {
      final data = await api.get('/api/chats');
      final list = data['chats'];
      if (list is List) {
        chats
          ..clear()
          ..addAll(list.map(ChatThread.fromJson).whereType<ChatThread>());
        final prefs = data['settings'];
        if (prefs is Map) chatAutoDays = (prefs['autoDeleteDays'] as num?)?.toInt() ?? 0;
        notifyListeners();
      }
    } on ApiException catch (e) {
      _handleSessionError(e);
      if (!silent) rethrow;
    } catch (_) {
      if (!silent) rethrow;
    }
  }

  /// مدة الحذف التلقائي لرسائلي بالأيام (0 = متوقف).
  int chatAutoDays = 0;

  /// محادثات قديمة دُمجت في محادثة واحدة مع الشخص نفسه: المعرّف السابق ← الحالي.
  final Map<String, String> chatMoved = {};

  Future<void> setChatAutoDays(int days) async {
    _requireLiveSession();
    await api.patch('/api/chats/settings', {'autoDeleteDays': days});
    chatAutoDays = days;
    notifyListeners();
    unawaited(fetchChats());
  }

  /// يحذف المحادثة من عندي فقط.
  Future<void> deleteChat(String threadId) async {
    _requireLiveSession();
    await api.delete('/api/chats/${Uri.encodeComponent(threadId)}');
    chats.removeWhere((c) => c.id == threadId);
    outbox.remove(threadId);
    notifyListeners();
  }

  /// يسحب رسالة لي لم تُقرأ من الطرفين.
  Future<void> deleteChatMessage(String threadId, String messageId) async {
    _requireLiveSession();
    await api.delete('/api/chats/${Uri.encodeComponent(threadId)}/messages/${Uri.encodeComponent(messageId)}');
  }

  /// رسائل لم يؤكدها الخادم بعد، لكل محادثة. تبقى عند الخروج من صفحتها.
  final Map<String, List<ChatMessage>> outbox = {};

  /// يبدأ محادثة مع البائع (أو يكمل المحادثة الموجودة) ويعيد معرّفها.
  Future<String> startChat(ListingItem listing, String text, {GeoPoint? location, String? clientId}) async {
    _requireLiveSession();
    final clean = text.trim();
    if (clean.isEmpty) throw const AppValidationException('اكتب رسالتك أولاً.');
    final data = await api.post('/api/chats', {
      'listingId': listing.id,
      'text': clean,
      if (location != null) 'location': location.toJson(),
      if (clientId != null) 'clientId': clientId,
    });
    final t = ChatThread.fromJson(data['chat']);
    if (t == null) throw const ApiException('حدث خطأ غير متوقع. حاول مرة أخرى.');
    chats
      ..removeWhere((c) => c.id == t.id)
      ..insert(0, t);
    notifyListeners();
    return t.id;
  }

  Future<List<ChatMessage>> fetchMessages(String threadId) async {
    _requireLiveSession();
    final data = await api.get('/api/chats/${Uri.encodeComponent(threadId)}/messages');
    final t = ChatThread.fromJson(data['chat']);
    if (t != null && t.id != threadId) chatMoved[threadId] = t.id;
    final i = chats.indexWhere((c) => c.id == (t?.id ?? threadId));
    if (i >= 0 && t != null) {
      chats[i] = t;
      notifyListeners();
    }
    final list = data['messages'];
    return list is List ? list.map(ChatMessage.fromJson).whereType<ChatMessage>().toList() : const [];
  }

  Future<ChatMessage> sendChatMessage(String threadId, String text,
      {GeoPoint? location, ChatAttachment? attachment, String? clientId, String? listingId}) async {
    _requireLiveSession();
    final clean = text.trim();
    if (clean.isEmpty && attachment == null) throw const AppValidationException('اكتب رسالتك أولاً.');
    final data = await api.post('/api/chats/${Uri.encodeComponent(threadId)}/messages', {
      'text': clean,
      if (location != null) 'location': location.toJson(),
      if (attachment != null) 'attachment': attachment.toJson(),
      if (listingId != null) 'listingId': listingId,
      if (clientId != null) 'clientId': clientId,
    });
    final m = ChatMessage.fromJson(data['message']);
    if (m == null) throw const ApiException('حدث خطأ غير متوقع. حاول مرة أخرى.');
    return m;
  }

  // ─────────── توثيق الهوية ───────────
  Future<void> fetchKyc() async {
    if (!canSyncWithServer) return;
    try {
      final data = await api.get('/api/kyc/me');
      _applyKyc(KycInfo.fromJson(data['kyc']));
    } on ApiException catch (e) {
      _handleSessionError(e);
    } catch (_) {}
  }

  void _applyKyc(KycInfo info) {
    kyc = info;
    kycStatus = switch (info.status) {
      'pending' => KycStatus.pendingReview,
      'verified' => KycStatus.verified,
      'rejected' => KycStatus.rejected,
      _ => KycStatus.unverified,
    };
    notifyListeners();
  }

  /// docType: national_id | iqama | passport
  Future<void> submitKycToServer(String docType, String idNumber,
      {String documentUrl = '', String selfieVideoUrl = '', String livenessCode = ''}) async {
    final clean = normalizeDigits(idNumber).replaceAll(RegExp(r'\s'), '');
    if (!RegExp(r'^[A-Za-z0-9]{6,20}$').hasMatch(clean)) {
      throw const AppValidationException('رقم المستند غير صحيح.');
    }
    if (!liveMode) {
      submitKyc(docType, clean);
      return;
    }
    _requireLiveSession();
    final data = await api.post('/api/kyc', {
      'docType': docType,
      'idNumber': clean,
      if (documentUrl.isNotEmpty) 'documentUrl': documentUrl,
      if (selfieVideoUrl.isNotEmpty) 'selfieVideoUrl': selfieVideoUrl,
      if (livenessCode.isNotEmpty) 'livenessCode': livenessCode,
    });
    _applyKyc(KycInfo.fromJson(data['kyc']));
  }

  // ─────────── الإشعارات ───────────
  Future<void> fetchNotifications({bool silent = true}) async {
    if (!liveMode) return;
    try {
      final data = await api.get('/api/notifications');
      final list = data['notifications'];
      if (list is List) {
        notifications
          ..clear()
          ..addAll(list.map(AppNotification.fromJson).whereType<AppNotification>());
        notifyListeners();
        unawaited(_pushNewToPhone());
      }
    } catch (_) {
      if (!silent) rethrow;
    }
  }

  // ── إشعارات الجوال المنبثقة ──
  DateTime? _lastPushedAt;
  bool notifySound = true;
  String notificationIconUrl = '';

  Future<void> _pushNewToPhone() async {
    final last = _lastPushedAt;
    final newest = notifications.isEmpty
        ? DateTime.now()
        : notifications.map((n) => n.at).reduce((a, b) => a.isAfter(b) ? a : b);
    if (last == null) {
      // أول تشغيل: لا نُغرق الجوال بالإشعارات القديمة.
      _lastPushedAt = newest;
      notifyListeners();
      return;
    }
    final fresh = notifications.where((n) => n.at.isAfter(last)).toList()..sort((a, b) => a.at.compareTo(b.at));
    if (fresh.isEmpty) return;
    _lastPushedAt = newest;
    notifyListeners();
    // إشعارات Firebase وصلت لشاشة الجوال من الخادم مباشرة.
    if (fresh.any((n) => n.scope == 'bell')) AppSounds.play('bell');
    fresh.removeWhere((n) => n.scope == 'bell');
    final push = PushService.instance;
    if (push.active) return;
    fresh.removeWhere((n) => push.prefs.muted.contains(n.category) || (n.kind == 'chat' && n.ref != null && n.ref == push.openThreadId));
    for (final n in fresh.length > 3 ? fresh.sublist(fresh.length - 3) : fresh) {
      await LocalNotify.instance.show(
        id: n.id.hashCode & 0x7fffffff,
        title: n.title,
        body: n.body,
        imageUrl: n.imageUrl,
        largeIconUrl: n.iconUrl.isNotEmpty ? n.iconUrl : (logoUrl.isNotEmpty ? logoUrl : notificationIconUrl),
        payload: '${n.kind}|${n.ref ?? ''}',
        sound: notifySound,
        color: brandPrimary ?? const Color(0xFF059669),
        category: push.category(n.category),
        ownTone: n.tone,
        ownColor: n.color,
      );
    }
  }

  /// يسجل الجوال لاستقبال إشعارات هذا الحساب والتطبيق مغلق.
  Future<void> syncPush() async {
    if (canSyncWithServer) await PushService.instance.sync(api, verifiedUserId ?? '');
  }

  void markNotificationsSeen() {
    notificationsSeenAt = DateTime.now();
    notifyListeners();
  }

  /// تحديث شامل: الإعلانات، المحفظة، الطلبات، المحادثات، الإشعارات.
  Future<void> refreshAll() async {
    if (!liveMode) return;
    await refreshBackend();
    await fetchListings();
    if (canSyncWithServer) await fetchMyListings();
  }

  // ───────────────────── الملف الشخصي والمتابعة ─────────────────────
  /// روابط الصورة الشخصية والغلاف على السيرفر (https).
  String avatarUrl = '';
  String coverUrl = '';
  String coverPath = '';
  String bio = '';
  /// male | female | '' : علامة الجنس في الملف الشخصي.
  String myGender = '';
  /// تفاصيل ملفي (العمل، التعليم، العنوان، اللغات، روابط التواصل).
  Map<String, dynamic> myDetails = const {};
  String myPublicCvId = '';
  int followersCount = 0;
  int followingCount = 0;

  /// صورة شخصية قابلة للعرض: رابط السيرفر أو الملف المحلي.
  String get avatarSource => avatarUrl.isNotEmpty ? avatarUrl : (avatarPath ?? '');
  String get coverSource => coverUrl.isNotEmpty ? coverUrl : coverPath;

  // أوسمتي ومستوى حسابي.
  List<BadgeInfo> myBadges = const [];
  int myTier = 0;
  bool myStaff = false;
  String myStaffTitle = '';

  /// إظهار أو إخفاء شارة «مشرف» في بروفايلي.
  Future<void> setModeratorBadgeVisible(bool show) async {
    _requireLiveSession();
    await api.patch('/api/me/profile', {'showModeratorBadge': show});
    if (moderator != null) moderator = {...moderator!, 'showBadge': show};
    await fetchMyBadges();
  }
  bool myVerified = false;

  Future<void> fetchMyBadges() async {
    if (!canSyncWithServer) return;
    try {
      _applyBadges(await api.get('/api/badges/me'));
    } catch (_) {}
  }

  void _applyBadges(Map<String, dynamic> data) {
    myBadges = BadgeInfo.listFrom(data['badges']);
    myTier = ((data['tier'] as num?)?.toInt() ?? 0).clamp(0, 4);
    myStaff = data['staff'] == true;
    myStaffTitle = data['staffTitle']?.toString() ?? '';
    myVerified = data['verified'] == true;
    notifyListeners();
  }

  /// إخفاء أو إظهار وسام من ملفي.
  Future<void> setBadgeHidden(String id, bool hidden) async {
    _requireLiveSession();
    final ids = {for (final b in myBadges) if (b.hidden) b.id};
    hidden ? ids.add(id) : ids.remove(id);
    _applyBadges(await api.patch('/api/badges/me', {'hidden': ids.toList()}));
  }

  String phoneVisibility = 'nobody';

  Future<void> setPhoneVisibility(String v) async {
    _requireLiveSession();
    await api.patch('/api/me/profile', {'phoneVisibility': v});
    phoneVisibility = v;
    notifyListeners();
  }

  // ── متجر زينة البروفايل ──
  Map<String, CosmeticItem> myCosmetics = const {};
  List<CosmeticItem> cosmeticCatalog = const [];
  Set<String> ownedCosmetics = const {};
  /// انتهاء القطع المؤقتة التي أملكها.
  Map<String, DateTime> cosmeticExpiry = const {};

  void _applyExpiry(Object? raw) {
    if (raw is! Map) return;
    cosmeticExpiry = {
      for (final e in raw.entries)
        if (DateTime.tryParse(e.value.toString()) != null) e.key.toString(): DateTime.parse(e.value.toString()),
    };
  }

  /// الأيام المتبقية لقطعة مؤقتة أملكها (null = دائمة).
  int? cosmeticDaysLeft(String id) {
    final exp = cosmeticExpiry[id];
    if (exp == null) return null;
    final d = exp.difference(DateTime.now()).inHours;
    return d <= 0 ? 0 : (d / 24).ceil();
  }

  Future<void> fetchCosmetics() async {
    _requireLiveSession();
    final data = await api.get('/api/cosmetics');
    final items = data['items'];
    cosmeticCatalog = items is List ? items.map(CosmeticItem.fromJson).whereType<CosmeticItem>().toList() : const [];
    ownedCosmetics = {for (final x in (data['owned'] as List? ?? const [])) x.toString()};
    _applyExpiry(data['expiry']);
    _applyEquipped(data['equipped']);
    _applyBalance(data);
    notifyListeners();
  }

  // ── رقم المعرّف (ID) والأرقام المميزة ──
  PublicIdInfo? myPid;
  /// تقدمي نحو شعار التميز التالي: {id, spent, next}.
  Map<String, dynamic>? myEmblem;

  Future<PublicIdInfo?> fetchMyId() async {
    _requireLiveSession();
    final data = await api.get('/api/ids/me');
    myPid = PublicIdInfo.fromJson(data['id']) ?? myPid;
    myEmblem = data['emblem'] is Map ? Map<String, dynamic>.from(data['emblem'] as Map) : null;
    _applyBalance(data);
    notifyListeners();
    return myPid;
  }

  Future<PublicIdInfo?> buyPremiumId(String id) async {
    _requireLiveSession();
    final data = await api.post('/api/ids/buy', {'id': id});
    myPid = PublicIdInfo.fromJson(data['id']) ?? myPid;
    myEmblem = data['emblem'] is Map ? Map<String, dynamic>.from(data['emblem'] as Map) : null;
    _applyBalance(data);
    notifyListeners();
    return myPid;
  }


  /// مشترياتي: القطع والأرقام المميزة مع حالتها ومدتها، وسجل الشراء.
  Future<Map<String, dynamic>> fetchPurchases() async {
    _requireLiveSession();
    final data = await api.get('/api/me/purchases');
    _applyBalance(data);
    notifyListeners();
    return data;
  }

  void _applyEquipped(Object? eq) {
    if (eq is! Map) return;
    final out = <String, CosmeticItem>{};
    for (final e in eq.entries) {
      // القطعة المنتهية لا تُعرض حتى لو كانت مجهزة.
      final match = cosmeticCatalog.where((c) => c.id == e.value.toString() && ownedCosmetics.contains(c.id));
      if (match.isNotEmpty) out[e.key.toString()] = match.first;
    }
    myCosmetics = out;
  }

  Future<void> buyCosmetic(CosmeticItem it) async {
    _requireLiveSession();
    final data = await api.post('/api/cosmetics/${Uri.encodeComponent(it.id)}/buy', {});
    ownedCosmetics = {for (final x in (data['owned'] as List? ?? const [])) x.toString()};
    _applyExpiry(data['expiry']);
    _applyEquipped(data['equipped']);
    _applyBalance(data);
    notifyListeners();
  }

  Future<void> equipCosmetic(String type, String? id) async {
    _requireLiveSession();
    final data = await api.post('/api/cosmetics/equip', {'type': type, 'id': id});
    _applyEquipped(data['equipped']);
    notifyListeners();
  }

  /// مسح التأثيرات: يلغي تفعيل كل الزينة (المشتريات تبقى، والـ ID لا يتغير).
  Future<void> resetCosmetics() async {
    _requireLiveSession();
    final data = await api.post('/api/cosmetics/reset', {});
    _applyEquipped(data['equipped']);
    myCosmetics = const {};
    notifyListeners();
  }

  void _applyMyProfile(PublicProfile p) {
    if (p.name.isNotEmpty) userName = p.name;
    myCosmetics = p.cosmetics;
    if (p.pid != null) myPid = p.pid;
    phoneVisibility = p.phoneVisibility;
    avatarUrl = p.avatarUrl;
    coverUrl = p.coverUrl;
    bio = p.bio;
    followersCount = p.followers;
    myGender = p.gender;
    myDetails = p.details;
    myPublicCvId = p.cvId;
    followingCount = p.following;
    notifyListeners();
  }

  Future<void> fetchMyProfile() async {
    if (!canSyncWithServer) return;
    try {
      final raw = (await api.get('/api/me/profile'))['profile'];
      final p = PublicProfile.fromJson(raw);
      if (p != null) _applyMyProfile(p);
      _readPendingName(raw);
    } on ApiException catch (e) {
      _handleSessionError(e);
    } catch (_) {}
  }

  /// يرفع صورة (JPEG/PNG/WEBP) للسيرفر ويعيد رابطها الدائم.
  Future<String> uploadImage(List<int> bytes, {String contentType = 'image/jpeg', bool private = false}) async {
    _requireLiveSession();
    if (bytes.isEmpty) throw const AppValidationException('الصورة فارغة.');
    if (bytes.length > 1500 * 1024) {
      throw const AppValidationException('الصورة كبيرة جداً (الحد 1.5 ميجا).');
    }
    final data = await api.postBytes(private ? '/api/uploads?purpose=kyc' : '/api/uploads', bytes, contentType);
    final url = data['url']?.toString() ?? '';
    if (!url.startsWith('https://')) throw const ApiException('حدث خطأ غير متوقع. حاول مرة أخرى.');
    return url;
  }

  /// يرفع ملف PDF (السيرة الذاتية) ويعيد رابطه.
  Future<String> uploadDocument(List<int> bytes) async {
    _requireLiveSession();
    if (bytes.length < 5) throw const AppValidationException('الملف فارغ.');
    if (bytes.length > 5 * 1024 * 1024) throw const AppValidationException('الملف كبير جداً (الحد 5 ميجا).');
    final data = await api.postBytes('/api/uploads/document', bytes, 'application/pdf');
    final url = data['url']?.toString() ?? '';
    if (!url.startsWith('https://')) throw const ApiException('حدث خطأ غير متوقع. حاول مرة أخرى.');
    return url;
  }

  /// يرفع رسالة صوتية (M4A) ويعيد رابطها.
  Future<String> uploadAudio(List<int> bytes) async {
    _requireLiveSession();
    if (bytes.length > 5 * 1024 * 1024) throw const AppValidationException('الرسالة الصوتية طويلة جداً.');
    final data = await api.postBytes('/api/uploads/audio', bytes, 'audio/mp4');
    final url = data['url']?.toString() ?? '';
    if (!url.startsWith('https://')) throw const ApiException('حدث خطأ غير متوقع. حاول مرة أخرى.');
    return url;
  }

  /// يرفع فيديو الإعلان (MP4) ويعيد رابطه.
  Future<String> uploadVideo(List<int> bytes, {bool private = false}) async {
    _requireLiveSession();
    if (bytes.isEmpty) throw const AppValidationException('الفيديو فارغ.');
    if (bytes.length > (private ? 25 : maxVideoMB) * 1024 * 1024) {
      throw AppValidationException('حجم الفيديو كبير. صوّر مقطعاً أقصر.');
    }
    final data = await api.postBytes(
        private ? '/api/uploads/video?purpose=kyc' : '/api/uploads/video', bytes, 'video/mp4');
    final url = data['url']?.toString() ?? '';
    if (!url.startsWith('https://')) throw const ApiException('حدث خطأ غير متوقع. حاول مرة أخرى.');
    return url;
  }

  /// تحديث الاسم والنبذة والصور على السيرفر (أو محلياً في الوضع التجريبي).
  Future<void> updateMyProfile({String? name, String? bio, String? avatarUrl, String? coverUrl, String? gender, Map<String, dynamic>? details}) async {
    if (name != null && name.trim().length < 2) {
      throw const AppValidationException('الاسم يجب أن يكون حرفين على الأقل.');
    }
    if (!liveMode) {
      if (name != null) userName = name.trim();
      if (bio != null) this.bio = bio.trim();
      if (gender != null) myGender = gender;
      if (details != null) myDetails = details;
      notifyListeners();
      return;
    }
    _requireLiveSession();
    final data = await api.patch('/api/me/profile', {
      if (name != null) 'name': name.trim(),
      if (bio != null) 'bio': bio.trim(),
      if (avatarUrl != null) 'avatarUrl': avatarUrl,
      if (coverUrl != null) 'coverUrl': coverUrl,
      if (gender != null) 'gender': gender,
      if (details != null) 'details': details,
    });
    final p = PublicProfile.fromJson(data['profile']);
    if (p != null) _applyMyProfile(p);
    _readPendingName(data['profile']);
  }

  /// اسم جديد طلبه المستخدم ولم تعتمده الإدارة بعد.
  String? pendingName;

  void _readPendingName(Object? raw) {
    final v = raw is Map ? raw['pendingName']?.toString() : null;
    pendingName = v == null || v.isEmpty ? null : v;
    if (raw is Map && raw['hideOnline'] is bool) hideOnline = raw['hideOnline'] as bool;
    notifyListeners();
  }

  /// تعديل خصوصية ملفي. يعيد الإعدادات كما حفظها الخادم.
  Future<Map<String, dynamic>?> setPrivacy(Map<String, Object> changes) async {
    _requireLiveSession();
    final data = await api.patch('/api/me/profile', {'privacy': changes});
    _readPendingName(data['profile']);
    return PublicProfile.fromJson(data['profile'])?.privacy;
  }

  /// إخفاء حالة الاتصال (النقطة الخضراء) عن الآخرين.
  bool hideOnline = false;

  Future<void> setHideOnline(bool hide) async {
    _requireLiveSession();
    final data = await api.patch('/api/me/profile', {'hideOnline': hide});
    _readPendingName(data['profile']);
  }

  /// الأصدقاء: من أتابعهم ومن يتابعونني، المتصلون أولاً.
  /// نكز مستخدم آخر (تنبيه لطيف).
  Future<void> pokeUser(String userId) async {
    _requireLiveSession();
    await api.post('/api/users/${Uri.encodeComponent(userId)}/poke', {});
  }

  /// يفتح (أو ينشئ) محادثة خاصة مع صديق ويعيد رقمها.
  Future<String> openDirectChat(String userId, {String? jobId}) async {
    _requireLiveSession();
    final data = await api.post('/api/chats/direct', {'userId': userId, if (jobId != null) 'jobId': jobId});
    final chat = data['chat'];
    final id = chat is Map ? chat['id']?.toString() ?? '' : '';
    if (id.isEmpty) throw const ApiException('تعذر فتح المحادثة. حاول مرة أخرى.');
    unawaited(fetchChats());
    return id;
  }

  Future<List<Map<String, dynamic>>> fetchFriends() async {
    if (!canSyncWithServer) return const [];
    final data = await api.get('/api/me/friends');
    return (data['friends'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<PublicProfile?> fetchUserProfile(String userId) async {
    if (!liveMode || userId.isEmpty) return null;
    return PublicProfile.fromJson((await api.get('/api/users/${Uri.encodeComponent(userId)}'))['profile']);
  }

  Future<List<ListingItem>> fetchUserListings(String userId) async {
    if (!liveMode || userId.isEmpty) return const [];
    final data = await api.get('/api/listings?seller=${Uri.encodeQueryComponent(userId)}&limit=60&country=$countryIso');
    final list = data['listings'];
    return list is List ? list.map(_listingFrom).whereType<ListingItem>().toList() : const [];
  }

  Future<List<ListingItem>> fetchFollowingFeed() async {
    if (!canSyncWithServer) return const [];
    final data = await api.get('/api/listings?following=1&limit=60');
    final list = data['listings'];
    return list is List ? list.map(_listingFrom).whereType<ListingItem>().toList() : const [];
  }

  /// متابعة أو إلغاء متابعة مستخدم. يعيد الملف المحدّث.
  Future<PublicProfile?> setFollowing(String userId, bool follow) async {
    _requireLiveSession();
    final path = '/api/users/${Uri.encodeComponent(userId)}/follow';
    final data = follow ? await api.post(path, {}) : await api.delete(path);
    followingCount = (followingCount + (follow ? 1 : -1)).clamp(0, 1 << 30);
    unawaited(fetchMyProfile());
    notifyListeners();
    return PublicProfile.fromJson(data['profile']);
  }

  /// الصداقة: إرسال طلب (أو قبول طلب وصلني) أو إلغاء الصداقة/سحب الطلب/رفضه.
  Future<PublicProfile?> setFriend(String userId, bool add) async {
    _requireLiveSession();
    final path = '/api/users/${Uri.encodeComponent(userId)}/friend';
    final data = add ? await api.post(path, {}) : await api.delete(path);
    notifyListeners();
    return PublicProfile.fromJson(data['profile']);
  }

  Future<PublicProfile?> respondFriendRequest(String requestId, bool accept) async {
    _requireLiveSession();
    final data = await api.post('/api/friend-requests/${Uri.encodeComponent(requestId)}/respond', {'accept': accept});
    notifyListeners();
    return PublicProfile.fromJson(data['profile']);
  }

  Future<List<UserMini>> fetchFollowList(String userId, {required bool followers}) async {
    if (!liveMode) return const [];
    final data = await api.get('/api/users/${Uri.encodeComponent(userId)}/${followers ? 'followers' : 'following'}');
    final list = data['users'];
    return list is List ? list.map(UserMini.fromJson).whereType<UserMini>().toList() : const [];
  }

  /// سلة الوجبات.
  late final Cart cart = Cart(this);

  /// الطلب الوارد فوق أي صفحة، للمتجر والسائق.
  late final OrderAlerts alerts = OrderAlerts(this);

  // ─────────────────── الحفظ المحلي ───────────────────
  /// رمز جهاز فُعّل شاشة طلبات لمتجر: يفتح التطبيق عليها مباشرة حتى تُغلق.
  String orderScreen = '';
  Future<void> setOrderScreen(String token) async {
    orderScreen = token;
    notifyListeners();
    await saveLocal('order_screen', token.isEmpty ? null : token);
  }

  Future<void> saveLocal(String key, String? value) async => _store?.writeAll({key: value});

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
    // المعرّف كما حُفظ: ثيمات الإدارة تُحمّل بعده من آخر إعدادات محفوظة.
    themePresetId = store.getString(_Keys.themePreset) ?? themePresetId;
    themeChosenByUser = store.getBool(_Keys.themeChosen) ?? false;
    themeMotion = store.getBool(_Keys.themeMotion) ?? true;
    // الرابط المحفوظ يُستخدم فقط إذا لم يُثبّت رابط في نسخة البناء.
    final url = hasBuiltInBackend ? '' : (store.getString(_Keys.backendUrl) ?? '');
    if (url.isNotEmpty) {
      try {
        paypalBackendUrl = ApiClient.normalizeBaseUrl(url);
        backendStatus = BackendStatus.checking;
        backendMessage = 'جاري فحص الاتصال...';
      } on ApiException {
        paypalBackendUrl = '';
      }
    }
    if (_envAppKey.isEmpty) {
      appApiKey = store.getString(_Keys.appKey) ?? appApiKey;
    }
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
    viewCountry = store.getString(_Keys.viewCountry) ?? '';
    phoneVerified = store.getBool(_Keys.phoneVerified) ?? false;
    hasPassword = store.getBool(_Keys.hasPassword) ?? false;
    mustChangePassword = store.getBool(_Keys.mustChangePassword) ?? false;
    installId = store.getString(_Keys.installId) ?? '';
    liveTracking = store.getBool(_Keys.liveTracking) ?? false;
    _lastPushedAt = DateTime.tryParse(store.getString(_Keys.lastPushedAt) ?? '');
    if (installId.isEmpty) {
      final r = Random.secure();
      installId = List.generate(32, (_) => '0123456789abcdef'[r.nextInt(16)]).join();
    }
    verifiedUserId = store.getString(_Keys.verifiedUserId);
    cart.restore(store.getString('cart'));
    orderScreen = store.getString('order_screen') ?? '';
    sessionToken = store.getString(_Keys.sessionToken);
    if (!phoneVerified) {
      verifiedUserId = null;
      sessionToken = null;
    }
    avatarPath = store.getString(_Keys.avatarPath);
    avatarUrl = store.getString(_Keys.avatarUrl) ?? '';
    coverUrl = store.getString(_Keys.coverUrl) ?? '';
    coverPath = store.getString(_Keys.coverPath) ?? '';
    bio = store.getString(_Keys.bio) ?? '';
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
    if (liveMode) {
      listings
        ..clear()
        ..addAll(_decodeList(store.getString(_Keys.listingsCache))
            .map(ListingItem.fromJson)
            .whereType<ListingItem>());
    }
    final mine = liveMode ? const <ListingItem>[] : _decodeList(store.getString(_Keys.myListings))
        .map(ListingItem.fromJson)
        .whereType<ListingItem>()
        .where((l) => !listings.any((x) => x.id == l.id))
        .toList();
    listings.insertAll(0, mine);
    _remoteConfigJson = store.getString(_Keys.remoteConfig);
    final cached = _decodeJson(_remoteConfigJson);
    if (cached is Map<String, dynamic>) applyRemoteConfig(cached, notify: false);
    notifyListeners();
    if (paypalBackendUrl.isNotEmpty) {
      unawaited(refreshAll());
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
      _Keys.themeMotion: themeMotion,
      _Keys.themeChosen: themeChosenByUser,
      _Keys.backendUrl: hasBuiltInBackend ? null : paypalBackendUrl,
      _Keys.appKey: _envAppKey.isNotEmpty ? null : appApiKey,
      _Keys.remoteConfig: _remoteConfigJson,
      _Keys.listingsCache: liveMode
          ? jsonEncode(listings.take(120).map((l) => l.toJson()).toList())
          : null,
      _Keys.goldCoins: goldCoins,
      _Keys.paypalOps: totalPaypalOps,
      _Keys.loggedIn: isLoggedIn,
      _Keys.guest: isGuest,
      _Keys.userName: userName,
      _Keys.userPhone: userPhone,
      _Keys.pendingOrderId: pendingOrderId,
      _Keys.pendingOrderCoins: pendingOrderCoins,
      _Keys.countryIso: countryIso,
      _Keys.viewCountry: viewCountry,
      _Keys.phoneVerified: phoneVerified,
      _Keys.hasPassword: hasPassword,
      _Keys.mustChangePassword: mustChangePassword,
      _Keys.installId: installId,
      _Keys.liveTracking: liveTracking,
      _Keys.lastPushedAt: _lastPushedAt?.toIso8601String(),
      _Keys.verifiedUserId: verifiedUserId,
      _Keys.sessionToken: sessionToken,
      _Keys.avatarPath: avatarPath,
      _Keys.avatarUrl: avatarUrl,
      _Keys.coverUrl: coverUrl,
      _Keys.coverPath: coverPath,
      _Keys.bio: bio,
      _Keys.userLocation:
          userLocation == null ? null : jsonEncode(userLocation!.toJson()),
      _Keys.purchaseRequests:
          jsonEncode(purchaseRequests.take(100).map((r) => r.toJson()).toList()),
      _Keys.shippingRequests:
          jsonEncode(shippingRequests.take(100).map((r) => r.toJson()).toList()),
      _Keys.myListings: liveMode
          ? null
          : jsonEncode(myListings.take(200).map((l) => l.toJson()).toList()),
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
  int bumpCostCoins = 5, goldCoins = 1250;
  // رسوم من الإدارة تُعرض للمستخدم قبل الخصم (0 = مجاناً).
  int nameChangeCostCoins = 0, chatMediaCostCoins = 0;
  // شحن عدد يكتبه المستخدم (من الإدارة): سعر العملة بالهللة والحد الأدنى والأعلى.
  int coinPriceHalalas = 38, customMinCoins = 20, customMaxCoins = 100000;
  bool get customCoinsEnabled => coinPriceHalalas > 0;
  double get coinPriceSar => coinPriceHalalas / 100;
  /// الإجمالي بالريال.
  double customCoinsSar(int coins) => coins * coinPriceHalalas / 100;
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

  void updatePricingRules({
    int? auctionFee,
    int? standardAdCost,
    int? featuredAdCost,
    int? adDays,
    int? featuredDays,
    int? bumpCost,
  }) {
    if (auctionFee != null && auctionFee >= 0) auctionEntryFeeCoins = auctionFee;
    if (standardAdCost != null && standardAdCost >= 0) standardAdCostCoins = standardAdCost;
    if (featuredAdCost != null && featuredAdCost >= 0) {
      featuredAdCostCoins = featuredAdCost;
    }
    if (bumpCost != null && bumpCost >= 0) bumpCostCoins = bumpCost;
    if (adDays != null && adDays > 0) adDurationDays = adDays;
    if (featuredDays != null && featuredDays > 0) featuredDurationDays = featuredDays;
    notifyListeners();
  }

  int totalPaypalOps = 0;

  bool isLoggedIn = false, isGuest = false, verifiedOnly = false;
  bool useGeoFilter = false;
  String userName = 'أحمد الشمري', userPhone = '+966 55 123 4567';
  KycStatus kycStatus = KycStatus.unverified;

  /// المناطق والمدن والأحياء لدولة المستخدم (من السيرفر حسب مفتاح رقم الجوال).
  Map<String, Map<String, List<String>>> geo = {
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
    const CategoryItem('furniture', 'أثاث', Icons.chair_rounded),
    const CategoryItem('rentals', 'شقق وغرف', Icons.apartment_rounded, rental: true),
    const CategoryItem('cars', 'سيارات', Icons.directions_car_rounded),
    const CategoryItem('phones', 'هواتف', Icons.smartphone_rounded),
    const CategoryItem('auctions', 'مزاد', Icons.gavel_rounded),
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

  // مطابقة لباقات السيرفر الافتراضية حتى تعمل قبل أول مزامنة.
  final List<CoinPkg> packages = [
    CoinPkg('باقة 50 عملة', 50, 0, 18.75, usd: 5.00),
    CoinPkg('باقة 150 عملة', 150, 0, 48.75, usd: 13.00),
    CoinPkg('باقة 400 عملة', 400, 0, 120, usd: 32.00, badge: 'الأكثر طلباً'),
    CoinPkg('باقة 1000 عملة', 1000, 0, 270, usd: 72.00, badge: 'الأوفر'),
  ];

  /// الإعلانات المعروضة: نتائج الخادم، وحتى تصل تُعرض مطابقات المحمّل.
  List<ListingItem> get filtered {
    final found = serverResults;
    if (found == null) return _loadedMatches;
    return [
      for (final l in found)
        if ((enableAuctions || !l.isAuction) && (enableRentals || !l.isRental)) l,
    ];
  }

  /// أول قسم إعلانات يعرض كل ما ليس في غيره، فلا يضيع إعلان حُذف قسمه.
  ({bool except, Set<String> ids})? get _mainScope {
    final m = main;
    if (m == null || m.kind != 'market' || catId != 'all') return null;
    final markets = [for (final x in mains) if (x.kind == 'market') x];
    return markets.first.id == m.id ? (except: true, ids: {for (final x in markets.skip(1)) ...x.items}) : (except: false, ids: m.items.toSet());
  }

  @override
  String get sectionSort => main?.kind == 'market' ? main!.sort : 'newest';

  @override
  Map<String, String> get sectionFilters {
    final s = _mainScope;
    return s == null || s.ids.isEmpty ? const {} : {s.except ? 'notCategories' : 'categories': s.ids.join(',')};
  }

  @override
  Map<String, String> get listingFilters => {
        if (catId == 'auctions') 'type': 'auction' else if (catId != 'all') 'category': catId,
        if (pickedStore != null) 'seller': pickedStore!.id,
        if (pickedStore != null && storeSection.isNotEmpty) 'section': storeSection,
        if (query.trim().isNotEmpty) 'q': query.trim(),
        if (conditionFilter != 'الكل') 'condition': conditionFilter,
        if (verifiedOnly) 'verified': '1',
        if (minPrice != null) 'minPrice': '$minPrice',
        if (maxPrice != null) 'maxPrice': '$maxPrice',
        if (useGeoFilter) ...{
          if (region.isNotEmpty) 'region': region,
          if (gov.isNotEmpty && gov != allCities) 'gov': gov,
          if (district.isNotEmpty && district != allDistricts) 'district': district,
        },
      };

  List<ListingItem> get _loadedMatches {
    final q = query.trim().toLowerCase();
    final scope = _mainScope;
    final list = listings.where((l) {
      if (scope != null && scope.ids.contains(l.categoryId) == scope.except) return false;
      if (pickedStore != null && (l.sellerId != pickedStore!.id || (storeSection.isNotEmpty && l.section != storeSection))) return false;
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
      if (minPrice != null && l.priceSar < minPrice!) return false;
      if (maxPrice != null && l.priceSar > maxPrice!) return false;
      if (nearbyKm > 0) {
        final km = distanceKmTo(l);
        if (km == null || km > nearbyKm) return false;
      }
      if (useGeoFilter) {
        if (region.isNotEmpty && !geoMatches(l.region, region)) return false;
        if (gov.isNotEmpty && gov != allCities && !geoMatches(l.gov, gov)) return false;
        if (district.isNotEmpty && district != allDistricts && !geoMatches(l.district, district)) return false;
      }
      if (q.isNotEmpty) {
        final hay =
            '${l.title} ${l.district} ${l.gov} ${l.seller}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
    switch (sortMode != 'newest' ? sortMode : sectionSort) {
      case 'nearest':
        list.sort((a, b) => (distanceKmTo(a) ?? 1e9).compareTo(distanceKmTo(b) ?? 1e9));
      case 'priceLow':
        list.sort((a, b) => a.priceSar.compareTo(b.priceSar));
      case 'priceHigh':
        list.sort((a, b) => b.priceSar.compareTo(a.priceSar));
      default:
        list.sort((a, b) {
          if (a.isFeatured != b.isFeatured) return a.isFeatured ? -1 : 1;
          return b.bumpedAt.compareTo(a.bumpedAt);
        });
    }
    return list;
  }

  void loginAsGuest() {
    isLoggedIn = true;
    isGuest = true;
    notifyListeners();
  }

  bool _registerRequested = false;

  /// يفتح شاشة الدخول من داخل التطبيق، على «مستخدم جديد» عند [register].
  void openLogin({bool register = false}) {
    logout();
    _registerRequested = register;
  }

  /// يُقرأ مرة واحدة عند بناء شاشة الدخول.
  bool takeRegisterRequest() {
    final r = _registerRequested;
    _registerRequested = false;
    return r;
  }

  void logout() {
    resetFinder();
    // الزائر الذي يسجّل دخوله ليرسل طلبه تبقى سلته.
    cart.forget(keepLines: isGuest);
    outbox.clear();
    if (canSyncWithServer) unawaited(PushService.instance.detach(api));
    unawaited(driver.stop());
    alerts.stop();
    moderator = null;
    modPermissions = const {};
    partnerInfo = null;
    testInfo = null;
    myPid = null;
    cosmeticExpiry = const {};
    pendingName = null;
    viewCountry = '';
    viewing = 'ALL';
    countryChoices = const [];
    isLoggedIn = false;
    isGuest = false;
    phoneVerified = false;
    verifiedUserId = null;
    sessionToken = null;
    hasPassword = false;
    mustChangePassword = false;
    _tempPassword = null;
    _otpAt = null;
    _passwordKnown = false;
    if (liveTracking) unawaited(stopLiveTracking());
    myBadges = const [];
    myTier = 0;
    myStaff = false;
    passwordResetPending = false;
    if (liveMode) {
      // بيانات الحساب كلها من السيرفر: تُمسح من الجهاز عند الخروج.
      avatarUrl = '';
      coverUrl = '';
      bio = '';
      followersCount = 0;
      followingCount = 0;
      chats.clear();
      notifications.clear();
      _myServerListings.clear();
      purchaseRequests.clear();
      shippingRequests.clear();
      coinGrants.clear();
      kyc = const KycInfo();
      kycStatus = KycStatus.unverified;
      goldCoins = 0;
    }
    notifyListeners();
  }

  void setCategory(String id) {
    // قسم فُتح من مربع أو بنر: ينتقل إلى قسمه الرئيسي.
    final home = mains.where((m) => m.kind == 'market' && m.items.contains(id)).firstOrNull;
    if (home != null) {
      if (home.id != main?.id) {
        pickedStore = null;
        clearStores();
      }
      _mainId = home.id;
    }
    catId = id;
    scheduleSearch();
    notifyListeners();
  }

  /// المطعم أو المتجر المختار في القسم المفتوح، ويبقى عند تغيير الفرعي.
  ListingStore? pickedStore;
  void setStore(ListingStore? s) {
    if (pickedStore?.id == s?.id) return;
    pickedStore = s;
    storeSection = '';
    scheduleSearch();
    notifyListeners();
  }

  /// قسم داخل المطعم المختار، أو فارغ لكل أصنافه.
  String storeSection = '';
  void setStoreSection(String name) {
    storeSection = name;
    scheduleSearch();
    notifyListeners();
  }

  @override
  bool get wantsStores => main?.kind == 'market' && main?.stores == true;

  /// إعلانات القسم المفتوح المحمّلة، دون حصرها بمطعم.
  @override
  Iterable<ListingItem> get loadedInSection => listings.where((l) => main?.items.contains(l.categoryId) == true && (catId == 'all' || l.categoryId == catId));

  void setQuery(String v) {
    if (query == v) return;
    query = v;
    scheduleSearch();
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
    scheduleSearch();
    notifyListeners();
  }

  void clearFilters() {
    catId = 'all';
    pickedStore = null;
    query = '';
    conditionFilter = 'الكل';
    verifiedOnly = false;
    useGeoFilter = false;
    sortMode = 'newest';
    minPrice = null;
    maxPrice = null;
    nearbyKm = 0;
    scheduleSearch();
    notifyListeners();
  }

  // فلتر متقدم: الترتيب، نطاق السعر، والإعلانات القريبة مني.
  @override
  String sortMode = 'newest'; // newest | nearest | priceLow | priceHigh
  double? minPrice, maxPrice;
  @override
  double nearbyKm = 0; // 0 = بدون حد

  int get activeFilterCount =>
      (useGeoFilter ? 1 : 0) +
      (conditionFilter != 'الكل' ? 1 : 0) +
      (verifiedOnly ? 1 : 0) +
      (sortMode != 'newest' ? 1 : 0) +
      (minPrice != null || maxPrice != null ? 1 : 0) +
      (nearbyKm > 0 ? 1 : 0);

  void setAdvancedFilters({required String sort, double? min, double? max, required double km}) {
    sortMode = sort;
    minPrice = min;
    maxPrice = max;
    nearbyKm = km;
    scheduleSearch();
    notifyListeners();
  }

  /// المسافة بالكيلومتر بين موقعي والإعلان (null إن لم يتوفر أحدهما).
  double? distanceKmTo(ListingItem l) {
    final me = userLocation;
    final loc = l.location;
    if (me == null || loc == null) return null;
    return me.distanceTo(loc) / 1000;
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
    String description = '',
    GeoPoint? location,
  }) {
    final requiredCoins = isFeatured ? featuredAdCostCoins : standardAdCostCoins;
    if (goldCoins < requiredCoins) {
      return false;
    }
    if (requiredCoins > 0) {
      goldCoins -= requiredCoins;
    }
    final rental = isRental || isRentalCategory(categoryId) || rentalPeriod.isNotEmpty;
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
        description: description.isNotEmpty ? description : 'لم يكتب البائع وصفاً لهذا الإعلان.',
      ),
    );
    notifyListeners();
    return true;
  }

  bool bumpListing(ListingItem item) {
    if (goldCoins < bumpCostCoins) return false;
    goldCoins -= bumpCostCoins;
    item.bumpedAt = DateTime.now();
    notifyListeners();
    return true;
  }

  bool featureListing(ListingItem item) {
    if (item.isFeatured) return true;
    if (goldCoins < featuredAdCostCoins) return false;
    goldCoins -= featuredAdCostCoins;
    item.isFeatured = true;
    notifyListeners();
    return true;
  }

  /// الوضع التجريبي فقط (بدون سيرفر).
  void submitKyc(String docType, String idNum) {
    final tail = idNum.length > 4 ? idNum.substring(idNum.length - 4) : idNum;
    kyc = KycInfo(status: 'pending', docType: docType, maskedId: '••••$tail');
    kycStatus = KycStatus.pendingReview;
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
  Timer? _configTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    installLivePreview(owner: state);
    // الإشعارات المنبثقة (للمسجلين والزوار) بعد تحميل الإعدادات.
    PopupCenter.openScreen = (s) => openAppScreen(state, s);
    PopupCenter.screenOn = state.screenOn;
    // إعدادات الإدارة: كل 5 دقائق، وكل دقيقة أثناء الصيانة حتى يعود التطبيق وحده.
    _configTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) return;
      unawaited(state.refreshConfigIfStale(
        minAge: state.maintenanceMode ? const Duration(seconds: 55) : Duration(minutes: setting('client.configMinutes', 5)) - const Duration(seconds: 5),
      ));
    });
    Future.delayed(const Duration(seconds: 4), () => PopupCenter.instance.check(state, force: true));
  }

  @override
  void dispose() {
    _configTimer?.cancel();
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
    // الأيقونة البديلة تُطبَّق والتطبيق في الخلفية، ولا تقطع دفعاً جارياً أو موقعاً يُشارك.
    if (lifecycle == AppLifecycleState.paused && state.pendingOrderId == null && !state.driver.running) unawaited(LauncherLook.apply());
    // الرجوع من صفحة الدفع: تأكيد الطلب وإضافة العملات تلقائياً.
    if (lifecycle == AppLifecycleState.resumed && state.pendingOrderId != null) {
      unawaited(state.checkPendingPayment(tryCapture: true));
    }
    // الإشعارات المنبثقة الجديدة عند الرجوع للتطبيق، والموسيقى تتوقف في الخلفية.
    if (lifecycle == AppLifecycleState.resumed) unawaited(state.refreshConfigIfStale());
    // العودة من إعدادات الجوال: يعرف الخادم إن سُمح بالإشعارات أو أُقفلت.
    if (lifecycle == AppLifecycleState.resumed) unawaited(state.syncPush());
    if (lifecycle == AppLifecycleState.resumed) unawaited(PopupCenter.instance.check(state));
    AmbienceMusic.instance.lifecycle(lifecycle);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([state, fullWidthScreens]),
      builder: (context, _) {
        final preset = state.themePreset;
        state.wearPreset(preset);
        return UiTextScope(texts: state.control.texts, looks: state.control.looks, icons: Icon.custom, fine: FineLook.current, child: MaterialApp(
          navigatorKey: appNavigatorKey,
          scrollBehavior: const AppScrollBehavior(),
          debugShowCheckedModeBanner: false,
          title: state.appName,
          locale: const Locale('ar', 'SA'),
          supportedLocales: const [Locale('ar', 'SA'), Locale('en', 'US')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: applyGlass(state.buildTheme(preset, Brightness.light), state),
          darkTheme: applyGlass(state.buildTheme(preset, Brightness.dark), state),
          themeMode: state.themeMode,
          themeAnimationDuration: const Duration(milliseconds: 320),
          themeAnimationCurve: Curves.easeOutCubic,
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            // التكيف التلقائي مع أي شاشة: حجم الخط حسب عرض الجهاز وإعداد النظام (بحدود آمنة لا تكسر الأزرار)،
            // وعلى الشاشات العريضة (تابلت) يتوسط المحتوى بعرض مريح للقراءة.
            final wide = mq.size.width > 900 && fullWidthScreens.value == 0;
            return MediaQuery(
              data: mq.copyWith(textScaler: TextScaler.linear(adaptiveTextScale(mq, state.fontScale))),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: AppBackground(
                  st: state,
                  child: wide
                      ? Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 860),
                            child: child ?? const SizedBox.shrink(),
                          ),
                        )
                      : child ?? const SizedBox.shrink(),
                ),
              ),
            );
          },
          home: state.orderScreen.isNotEmpty
              ? OrderBoardPage.device(state, key: ValueKey(state.orderScreen), token: state.orderScreen)
              : !state.isLoggedIn
              ? LoginPage(state)
              : state.mustSetPassword
                  ? SetPasswordPage(state)
                  : MainShell(state),
        ));
      },
    );
  }
}

/// يفتح ما يخص الإشعار مباشرة عند الضغط عليه من شاشة الجوال (المحادثة أو المزاد أو الطلب).
void openFromNotification(HarajState st, String kind, String ref) {
  // التطبيق قد يكون في بداية تشغيله: ننتظر أول رسم.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final nav = appNavigatorKey.currentState;
    if (nav == null || !st.isLoggedIn || st.isGuest || st.mustSetPassword) return;
    final open = notificationTarget(nav.context, st, kind, ref);
    if (open != null) {
      unawaited(open());
    } else {
      nav.push(stateRoute(st, () => NotificationsPage(st)));
    }
  });
  WidgetsBinding.instance.scheduleFrame();
}

/// فتح شاشة من زر في إشعار منبثق (المعرّفات نفسها في `SCREENS` على الخادم).
void openAppScreen(HarajState st, String screen) {
  final nav = appNavigatorKey.currentState;
  if (nav == null || !st.screenOn(screen)) return;
  Widget Function()? page;
  switch (screen) {
    case 'jobs':
      page = () => JobsPage(st);
    case 'coins':
      page = () => CoinStorePage(st);
    case 'store':
      page = () => CosmeticStorePage(st);
    case 'notifications':
      if (!st.isGuest) page = () => NotificationsPage(st);
    case 'support':
      page = () => SupportHubPage(st);
    case 'my_listings':
      page = () => MyListingsPage(st);
    case 'purchases':
      page = () => PurchaseRequestsPage(st);
    case 'shipping':
      page = () => PurchaseRequestsPage(st, tab: 'shipping');
    case 'business':
      page = () => BusinessModePage(st);
    case 'kyc':
      page = () => KycPage(st);
    case 'debts':
      page = () => DebtsPage(st);
    case 'finance':
      page = () => FinancePage(st);
    // تبويب أخفته الإدارة من الشريط يُفتح كصفحة مستقلة.
    case 'auctions' when !st.layoutIds('nav.tabs').contains('auctions'):
      page = () => AuctionsPage(st);
    case 'chats' when !st.layoutIds('nav.tabs').contains('chats'):
      page = () => ChatsPage(st);
  }
  if (page != null) {
    nav.push(stateRoute(st, page));
    return;
  }
  nav.popUntil((r) => r.isFirst);
  switch (screen) {
    case 'home' || 'profile' || 'auctions' || 'chats':
      st.openTab(screen);
    case 'add_listing':
      // قد تخفي الإدارة تبويب الإضافة من الشريط، فتُفتح كصفحة مستقلة.
      if (st.layoutIds('nav.tabs').contains('add')) {
        // رابط «إضافة إعلان» يعرض كل أنواع النشر مهما كان القسم المفتوح.
        st.openTab('publish');
      } else {
        openPublish(nav.context, st, onListing: (category, auction) {
          nav.push(stateRoute(st, () => AddListingPage(st, pick: (category: category, auction: auction, turn: 1), onAdded: () => nav.popUntil((r) => r.isFirst))));
        });
      }
    case 'rides':
      st.openTab('home');
      showRideChooser(nav.context, st);
  }
}

/// مسار صفحة يُعاد بناؤها تلقائياً عند أي تغيير في الحالة،
/// حتى تبقى الصفحات المفتوحة فوق بعضها مرتبطة بالبيانات الحية.
Route<T> stateRoute<T>(HarajState st, Widget Function() page, {String? look}) {
  return MaterialPageRoute<T>(
    builder: (_) => ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final w = page();
        return PageLook(id: look ?? _pageLookId(w), child: w);
      },
    ),
  );
}

/// اسم الشاشة في «كل شاشة على حدة» بالاستوديو (`finePages`).
String _pageLookId(Widget page) => switch (page) {
      ListingDetailPage() => 'details',
      ListingsMapPage() => 'map',
      AuctionDetailPage() => 'auctions',
      ChatsPage() => 'chats',
      ChatThreadPage() => 'thread',
      NotificationsPage() || NotificationSettingsPage() => 'notices',
      UserProfilePage() || FollowListPage() => 'person',
      EditProfilePage() || PrivacyPage() || BlockedUsersPage() => 'profile',
      KycPage() => 'kyc',
      LoginPage() || OtpVerifyPage() || SetPasswordPage() || BusinessSignupPage() => 'auth',
      JobsPage() || JobDetailPage() || JobEditorPage() || MyJobsPage() || ApplicantsPage()  => 'jobs',
      CvLibraryPage() || CvEditorPage() || CandidateDetailPage() => 'cv',
      UberRidePage() || RideRequestPage() => 'rides',
      TrackShipmentPage() => 'track',
      ModeratorHubPage() => 'staff',
      PurchaseRequestsPage() || ShippingRequestPage() || MyListingsPage() => 'requests',
      OrderBoardPage() || IncomingOrderPage() => 'board',
      IncomingJobPage() => 'business',
      BusinessModePage() || ApplyPage() || OrderScreensPage() => 'business',
      CosmeticStorePage() || CoinStorePage() => 'store',
      SupportHubPage() || SupportTicketsPage() || SupportChatPage() || GuestSupportPage() => 'support',
      _ => 'settings',
    };

/// رسالة سريعة موحدة الشكل (نجاح/خطأ) في أسفل الشاشة.
/// الرسالة المنبثقة الموحّدة: نصها ومكانها ومدتها وإيقافها يتحكم بها تطبيق الإدارة.
void showAppSnack(BuildContext context, String message, {bool error = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final text = AppMessages.resolve(message, error: error);
  if (text == null || text.trim().isEmpty) return;
  final p = context.palette;
  final mq = MediaQuery.maybeOf(context);
  final floating = AppMessages.floating || AppMessages.top;
  EdgeInsets? margin;
  if (AppMessages.top && mq != null) {
    margin = EdgeInsets.only(left: 14, right: 14, bottom: max(16.0, mq.size.height - mq.padding.top - 110));
  } else if (floating) {
    margin = const EdgeInsets.fromLTRB(14, 0, 14, 14);
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: error ? p.danger : null,
        duration: AppMessages.duration,
        behavior: floating ? SnackBarBehavior.floating : SnackBarBehavior.fixed,
        margin: margin,
        shape: floating ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)) : null,
        dismissDirection: AppMessages.top ? DismissDirection.up : DismissDirection.down,
        content: Row(
          children: [
            if (AppMessages.showIcon) ...[
              Icon(
                error ? Icons.error_outline_rounded : Icons.check_circle_rounded,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 10),
            ],
            Expanded(child: Text(text)),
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

  /// عرض فك الصورة بالبكسل: يوفر الذاكرة حين تُعرض صور كثيرة صغيرة معاً.
  final int? decodeWidth;

  const NetworkPhoto({
    super.key,
    required this.url,
    this.height,
    this.width,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.decodeWidth,
  });

  @override
  Widget build(BuildContext context) {
    // «حجم الصور» لهذه الشاشة من الاستوديو.
    final zoom = PageLook.photoScale(context);
    final height = this.height == null ? null : this.height! * zoom;
    final width = this.width == null ? null : this.width! * zoom;
    final decodeWidth = this.decodeWidth == null ? null : (this.decodeWidth! * (zoom > 1 ? zoom : 1)).ceil();
    final asset = AppImages.assetFor(url);
    final img = Image(
      image: ResizeImage.resizeIfNeeded(decodeWidth, null, asset == null ? NetworkImage(url) : AssetImage(asset, package: AppImages.assetPackage) as ImageProvider),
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
  final String initialTab;
  const MainShell(this.st, {super.key, this.initialTab = 'home'});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late String tab = widget.initialTab;

  Future<void> _select(String id) async {
    // الزائر يرى نافذة الدخول بدل صفحة لا يستطيع إكمالها.
    final st = widget.st;
    final main = st.main;
    // أقسام الأكل والتسوق: زر الوسط هو السلة، والنشر من أعلى القائمة.
    if (id == 'add' && main != null && main.cart) return openCart(context, st);
    if (id == 'add' && main?.kind == 'services') {
      // الخريطة والتفاصيل مفتوحة في الرئيسية: الزر يبحث عن سائق. ومن تبويب آخر يعود إليها.
      final search = st.rideSearch;
      if (tab == 'home' && search != null) return search();
      if (mounted) setState(() => tab = 'home');
      return;
    }
    if (id == 'add' || id == 'publish') return openPublish(context, st, section: id == 'publish' ? null : main, onListing: _write);
    if (st.isGuest && st.previewFocus == null && id == 'chats' && !await ensureSignedIn(context, st)) return;
    if (mounted) setState(() => tab = id);
  }

  // ما اختاره المستخدم من زر الإضافة. الرقم يتغير مع كل اختيار ليطبقه نموذج مفتوح دون مسح ما كُتب فيه.
  ({String category, bool auction, int turn}) _draft = (category: '', auction: false, turn: 0);

  void _write(String category, bool auction) {
    if (mounted) setState(() {
      _draft = (category: category, auction: auction, turn: _draft.turn + 1);
      tab = 'add';
    });
  }

  void _onTabRequest() {
    final id = widget.st.tabRequest.value;
    if (id != null && mounted) _select(id);
  }
  bool _navVisible = true;
  Timer? _navTimer;

  /// التبويب والقسم اللذان أُخفي الشريط فيهما: غيرهما يبدأ والشريط ظاهر.
  String _navPlace = '';

  /// ما سُحب منذ آخر تغيّر في الاتجاه، حتى تبلغ المسافة المحددة من الإدارة.
  double _navPull = 0;
  bool _navLeaving = false;

  bool get _navHides => widget.st.typography.navHideOnScroll && (tab == 'home' || fineText('navHideWhere') == 'all');

  void _navShow(bool show) {
    if (show != _navVisible) setState(() => _navVisible = show);
  }

  /// محتوى لا يُمرَّر لا يخفي الشريط، فلا توجد حركة تعيده بعدها.
  bool _navOnScroll(ScrollNotification n) {
    if (!_navHides || n.metrics.axis != Axis.vertical) return false;
    final any = fineText('navHideWhen') == 'move';
    final after = fine('navHideAfter');
    if (n is UserScrollNotification) {
      if (n.direction == ScrollDirection.idle) {
        // يختفي مع أي حركة ولا مدة لعودته: توقف الحركة يعيده.
        if (any && !_navVisible && fine('navReturn') == 0) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _navShow(true);
          });
        }
        return false;
      }
      _navPull = 0;
      _navLeaving = (any || n.direction == ScrollDirection.reverse) && n.metrics.maxScrollExtent - n.metrics.minScrollExtent > 80;
      if (!_navLeaving) {
        if (n.direction == ScrollDirection.forward) _navShow(true);
      } else if (after == 0) {
        _navShow(false);
      }
    } else if (n is ScrollUpdateNotification && _navLeaving && _navVisible && after > 0 && n.dragDetails != null) {
      _navPull += (n.scrollDelta ?? 0).abs();
      if (_navPull >= after) _navShow(false);
    }
    return false;
  }

  /// بعد رفع الإصبع يعود الشريط المخفي بعد المدة التي حددتها الإدارة، ثم يختفي ثانية إن حددت مدة بقائه.
  void _navAfterTouch() {
    _navTimer?.cancel();
    final wait = fine('navReturn');
    if (_navVisible || wait == 0 || !_navHides) return;
    Duration sec(double s) => Duration(milliseconds: (s * 1000).round());
    _navTimer = Timer(sec(wait), () {
      if (!mounted) return;
      setState(() => _navVisible = true);
      final stay = fine('navStay');
      if (stay == 0) return;
      _navTimer = Timer(sec(stay), () {
        if (mounted) setState(() => _navVisible = false);
      });
    });
  }

  RemotePoller? _poll;

  @override
  void initState() {
    super.initState();
    _resume;
    // أذونات الخرائط والمايك والملفات والإشعارات مرة واحدة بعد التثبيت.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || widget.st.previewFocus != null) return;
      final st = widget.st;
      if (st.openBusinessAfterLogin && !st.isGuest) {
        st.openBusinessAfterLogin = false;
        await Navigator.push(context, stateRoute(st, () => BusinessModePage(st)));
        if (!mounted) return;
      }
      // أذونات الجهاز بالأسلوب المحدد من الإدارة (أو الطلب الافتراضي إن لم تُضبط).
      await PermissionsFlow.run(context, st, fallback: () => requestStartupPermissions(context));
      _askedPermissions = true;
      await _checkPermissions();
      if (mounted && _blocked.isEmpty && !st.isGuest) await remindNotifyAccess(context);
      unawaited(st.syncPush());
    });
    widget.st.tabRequest.addListener(_onTabRequest);
    // تحديث اختياري متاح: تنبيه مرة واحدة لكل إصدار جديد.
    widget.st.addListener(_maybeOfferUpdate);
    // تحديث دوري خفيف: الإشعارات والمحادثات وحالة الطلبات.
    _poll = RemotePoller('client.homePollSec', 45, () {
      final st = widget.st;
      if (!st.liveMode) return;
      st.fetchNotifications();
      st.sendTelemetry();
      if (st.canSyncWithServer) st.fetchChats();
    });
  }

  List<Map<String, dynamic>> _blocked = const [];
  bool _askedPermissions = false;
  late final AppLifecycleListener _resume = AppLifecycleListener(onResume: _checkPermissions);

  Future<void> _checkPermissions() async {
    if (!_askedPermissions || widget.st.previewFocus != null) return;
    final list = await PermissionsFlow.blocking(widget.st);
    if (mounted && (list.isNotEmpty || _blocked.isNotEmpty)) setState(() => _blocked = list);
  }

  int _offeredBuild = 0;

  void _maybeOfferUpdate() {
    final st = widget.st;
    if (!mounted || !st.updateAvailable || st.updateRequired || _offeredBuild == st.latestBuild) return;
    _offeredBuild = st.latestBuild;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || st.previewFocus != null) return;
      if (await updatePromptDue(st.latestBuild) && mounted) await showUpdatePrompt(context, st);
    });
  }

  @override
  void dispose() {
    _navTimer?.cancel();
    _resume.dispose();
    _poll?.cancel();
    widget.st.removeListener(_maybeOfferUpdate);
    widget.st.tabRequest.removeListener(_onTabRequest);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // ترتيب التبويبات وظهورها من الإدارة؛ «الرئيسية» و«حسابي» لا يُخفيان.
    final tabs = widget.st.layoutIds('nav.tabs');
    if (!tabs.contains(tab)) tab = 'home';
    Widget page() => switch (tab) {
          'auctions' => AuctionsPage(widget.st),
          'add' => AddListingPage(widget.st, pick: _draft, onAdded: () => _select('home')),
          'chats' => ChatsPage(widget.st),
          'profile' => ProfilePage(widget.st),
          _ => HomePage(widget.st, onOpenProfile: () => _select('profile')),
        };
    final main = widget.st.main;
    final place = '$tab/${main?.id}';
    if (place != _navPlace) {
      _navPlace = place;
      _navVisible = true;
      _navTimer?.cancel();
    }
    // المخفي يبقى مكانه فارغاً، أو يتقارب ما حوله حسب الاستوديو.
    final slots = fineOn('hideKeep') ? widget.st.control.allIds('nav.tabs') : tabs;
    final cartBall = main != null && main.cart && tabs.contains('add');
    NavItem item(String id) => switch (id) {
          'auctions' => NavItem('nav_auctions', Icons.gavel_outlined, Icons.gavel_rounded, widget.st.tx('nav.auctions', 'المزاد'),
              live: hasLiveAuctions(widget.st), blank: !tabs.contains(id), color: fineColor('navTintAuctions') ?? const Color(0xFFF59E0B)),
          'add' => NavItem(main == null || main.buttonIcon == 'add' ? 'nav_add' : null, sectionIcon(main?.buttonIcon ?? 'add'), sectionIcon(main?.buttonIcon ?? 'add'),
              main == null || main.button.isEmpty ? widget.st.tx('nav.add', 'أضف إعلان') : main.button,
              ball: main == null || main.buttonSize == 0 ? widget.st.addButtonSize : main.buttonSize,
              color: main?.buttonColor ?? fineColor('navAddColor') ?? const Color(0xFF2563EB),
              ink: main?.buttonInk,
              badge: cartBall ? widget.st.cart.count : 0,
              blank: !tabs.contains(id),
              style: main?.buttonStyle ?? ''),
          'chats' => NavItem('nav_chats', Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, widget.st.tx('nav.chats', 'الرسائل'),
              badge: widget.st.unreadChats, blank: !tabs.contains(id), color: fineColor('navTintChats') ?? const Color(0xFF3B82F6)),
          'profile' => NavItem('nav_profile', Icons.person_outline_rounded, Icons.person_rounded, widget.st.tx('nav.profile', 'حسابي'),
              color: fineColor('navTintProfile') ?? const Color(0xFF8B5CF6)),
          _ => NavItem('nav_home', Icons.home_outlined, Icons.home_rounded, widget.st.tx('nav.home', 'الرئيسية'),
              color: fineColor('navTintHome') ?? const Color(0xFF10B981)),
        };
    // نسخة أقدم من المسموح: شاشة تحديث إلزامي بدل التطبيق.
    if (widget.st.updateRequired) return ForcedUpdatePage(st: widget.st);
    // إذن إجباري مرفوض: يتوقف التطبيق حتى يُمنح.
    if (_blocked.isNotEmpty) return PermissionBlockPage(cfg: widget.st.appPermissionsCfg, items: _blocked, onRecheck: _checkPermissions);
    // للمشرفين: زر «تحرير الواجهة مباشرة» يحوّل كل جزء لقابل للتعديل بالضغط عليه.
    return LiveEditOverlay(st: widget.st, child: Scaffold(
      // الإعلانات تظهر حول زر الإضافة وخلف الشريط بدل فراغ فوقه.
      // وبلا شريط تمتد كل الصفحات تحت الأيقونات، إلا نموذج النشر فزره في آخره.
      extendBody: tab == 'home' ? fineOn('homeUnderNav') || LuxNavBar.bare : LuxNavBar.bare && tab != 'add',
      body: widget.st.maintenanceMode || widget.st.countryBlocked
          ? Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(widget.st.maintenanceMode ? Icons.build_circle_outlined : Icons.public_off_rounded,
                        size: 64, color: context.palette.primary),
                    SizedBox(height: 12),
                    Text(widget.st.maintenanceMode ? 'التطبيق في وضع الصيانة حالياً' : 'التطبيق غير متاح في دولتك',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 20, fontWeight: FontWeight.bold)),
                    if ((widget.st.maintenanceMode ? widget.st.maintenanceMessage : widget.st.countryMessage).isNotEmpty) ...[
                      SizedBox(height: 8),
                      RawText(widget.st.maintenanceMode ? widget.st.maintenanceMessage : widget.st.countryMessage,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: context.palette.muted)),
                    ],
                    SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: widget.st.refreshBackend,
                      icon: Icon(Icons.refresh_rounded),
                      label: Text('إعادة المحاولة'),
                    ),
                    if (!widget.st.maintenanceMode && widget.st.isLoggedIn)
                      TextButton.icon(
                        onPressed: () {
                          widget.st.logout();
                          unawaited(widget.st.refreshBackend());
                        },
                        icon: Icon(Icons.logout_rounded),
                        label: Text('تسجيل الخروج'),
                      ),
                  ],
                ),
              ),
            )
          : NotificationListener<ScrollNotification>(
              // «إخفاء الشريط السفلي أثناء التمرير» من الإدارة، ومعه متى وكيف يختفي.
              onNotification: _navOnScroll,
              child: Listener(
                onPointerDown: (_) => _navTimer?.cancel(),
                onPointerUp: (_) => _navAfterTouch(),
                onPointerCancel: (_) => _navAfterTouch(),
                child: PageLook(id: tab, child: page()),
              ),
            ),
      bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
        // شريط السلة حين لا يكون زر الوسط هو السلة، أو دائماً حسب الاستوديو.
        if (tab == 'home' && (main == null || main.cart) && (!cartBall || fineText('cartBarWhen') == 'always')) CartBar(st: widget.st, aboveNav: _navVisible || !_navHides || fineText('navHideWay') == 'dim'),
        NavHider(
        visible: _navVisible || !_navHides,
        child: EditableRegion(
        st: widget.st,
        spec: EditSpecs.bottomNav,
        child: ListenableBuilder(
          listenable: widget.st.cart,
          builder: (_, __) => LuxNavBar(
            st: widget.st,
            index: slots.indexOf(tab),
            onSelect: (i) => _select(slots[i]),
            items: [for (final id in slots) item(id)],
          ),
        ),
      ),
      ),
      ]),
    ));
  }
}

class HomePage extends StatelessWidget {
  final HarajState st;
  final VoidCallback? onOpenProfile;
  const HomePage(this.st, {super.key, this.onOpenProfile});

  void _openFilters(BuildContext context) {
    String r = st.region;
    String g = st.gov;
    String d = st.district;
    String cond = st.conditionFilter;
    bool ver = st.verifiedOnly;
    bool geoOn = st.useGeoFilter;
    String sort = st.sortMode;
    double km = st.nearbyKm;
    final minCtrl = TextEditingController(text: st.minPrice?.toStringAsFixed(0) ?? '');
    final maxCtrl = TextEditingController(text: st.maxPrice?.toStringAsFixed(0) ?? '');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          // مناطق دولة المستخدم فقط، مع خيار «كل المدن» و«كل الأحياء».
          if (!st.geo.containsKey(r)) r = st.geo.keys.isEmpty ? '' : st.geo.keys.first;
          final govs = [HarajState.allCities, ...?st.geo[r]?.keys];
          if (!govs.contains(g)) g = HarajState.allCities;
          final dists = [HarajState.allDistricts, ...?st.geo[r]?[g]];
          if (!dists.contains(d)) d = HarajState.allDistricts;

          Future<void> pickKm(double v) async {
            if (v > 0 && st.userLocation == null) {
              final pt = await requireLocation(ctx, st, reason: 'نحتاج موقعك لعرض الإعلانات القريبة منك.');
              if (pt == null) return;
            }
            setS(() {
              km = v;
              if (v > 0 && sort == 'newest') sort = 'nearest';
            });
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(20, 4, 20, 28 + MediaQuery.viewInsetsOf(ctx).bottom),
            child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
                if (geoOn && st.geo.isNotEmpty) ...[
                  DropdownButtonFormField<String>(
                    key: ValueKey('region-$r'),
                    isExpanded: true,
                    initialValue: r,
                    decoration: const InputDecoration(labelText: 'المنطقة'),
                    items: st.geo.keys
                        .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                        .toList(),
                    onChanged: (v) => setS(() {
                      r = v ?? r;
                      g = HarajState.allCities;
                      d = HarajState.allDistricts;
                    }),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('city-$r-$g'),
                          isExpanded: true,
                          initialValue: g,
                          decoration: const InputDecoration(labelText: 'المدينة'),
                          items: govs
                              .map((e) =>
                                  DropdownMenuItem(value: e, child: Text(e)))
                              .toList(),
                          onChanged: (v) => setS(() {
                            g = v ?? g;
                            d = HarajState.allDistricts;
                          }),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('district-$r-$g-$d'),
                          isExpanded: true,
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
                const Text('الترتيب', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final e in const {
                      'newest': 'الأحدث',
                      'nearest': 'الأقرب لي',
                      'priceLow': 'الأقل سعراً',
                      'priceHigh': 'الأعلى سعراً',
                    }.entries)
                      PickChip.of(
                        Text(e.value),
                        selected: sort == e.key,
                        onSelected: (_) async {
                          if (e.key == 'nearest' && st.userLocation == null) {
                            final pt = await requireLocation(ctx, st, reason: 'نحتاج موقعك لترتيب الإعلانات حسب القرب.');
                            if (pt == null) return;
                          }
                          setS(() => sort = e.key);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(Icons.near_me_rounded, size: 18),
                    const SizedBox(width: 6),
                    const Text('الإعلانات القريبة مني', style: TextStyle(fontWeight: FontWeight.w800)),
                    const Spacer(),
                    if (st.userLocation != null)
                      Text(st.userLocation!.label, style: TextStyle(fontSize: 11, color: context.palette.muted)),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final v in const [0.0, ...kNearKm])
                      PickChip.of(
                        Text(v == 0 ? 'كل المسافات' : '${v.toInt()} كم'),
                        selected: km == v,
                        onSelected: (_) => pickKm(v),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text('نطاق السعر (ر.س)', style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: minCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'من', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: maxCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'إلى', isDense: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: cond,
                  decoration: const InputDecoration(labelText: 'الحالة'),
                  items: [
                    const DropdownMenuItem(value: 'الكل', child: Text('الكل')),
                    for (final o in st.control.activeOptions('listing.conditions', keep: cond == 'الكل' ? null : cond))
                      DropdownMenuItem(value: o.id, child: Text(o.label)),
                  ],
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
                          double? parseNum(String v) => double.tryParse(normalizeDigits(v).trim());
                          st.setAdvancedFilters(
                            sort: sort,
                            min: parseNum(minCtrl.text),
                            max: parseNum(maxCtrl.text),
                            km: km,
                          );
                          Navigator.pop(ctx);
                        },
                        child: const Text('تطبيق'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            ),
          );
        },
      ),
    );
  }

  Widget _headerButton(String label, IconData icon, VoidCallback onTap) => _HeaderButton(label: label, icon: icon, onTap: onTap);

  /// خانة البحث وزرا الخريطة والتصفية في سطر واحد.
  Widget _searchRow(BuildContext context) {
    final keep = fineOn('hideKeep');
    // زر مخفي: مكانه فارغ بحجمه، أو تتسع له خانة البحث.
    Widget? button(String key, Widget child) => fineOn(key) ? child : keep ? Visibility.maintain(visible: false, child: child) : null;
    final buttons = [
      // خريطة الإعلانات بصور المنتجات.
      button('homeMapShow', _headerButton('خريطة الإعلانات', Icons.map_rounded, () => Navigator.push(context, stateRoute(st, () => ListingsMapPage(st))))),
      button(
        'homeFilterShow',
        Badge(
          isLabelVisible: st.activeFilterCount > 0,
          label: Text('${st.activeFilterCount}'),
          child: _headerButton('تصفية الإعلانات', Icons.tune_rounded, () => _openFilters(context)),
        ),
      ),
    ].nonNulls;
    return Row(children: [
      if (fineOn('homeFieldShow')) Expanded(child: ListingSearchField(st)) else if (keep) const Spacer(),
      for (final (i, b) in buttons.indexed) ...[if (i > 0 || fineOn('homeFieldShow')) SizedBox(width: fine('homeBtnGap')), b],
    ]);
  }

  @override
  Widget build(BuildContext context) => AmbienceStage(st: st, screen: 'home', videoTarget: 'home', child: _buildHome(context));

  Widget _buildHome(BuildContext context) {
    final items = st.filtered;
    Future<void> refresh() async {
      if (st.liveMode) {
        await st.refreshAll();
        if (context.mounted && st.marketError != null) {
          showAppSnack(context, st.marketError!, error: true);
        }
      }
    }

    final slimSearch = fineText('homeBoxStyle') == 'slim';
    final mains = st.mains, main = st.main;
    // قسم ليس إعلانات: صف الأقسام الرئيسية وتحته محتواه.
    final special = main != null && main.kind != 'market';
    final entries = [
      const CategoryEntry(id: 'all', label: 'الكل', icon: Icons.apps_rounded),
      for (final c in st.shownCategories) if (main == null || main.items.contains(c.id)) CategoryEntry(id: c.id, label: c.name, icon: c.icon, iconUrl: c.iconUrl),
      // المشاوير والوظائف هنا فقط إن لم يكن لها قسم رئيسي.
      if (st.ridesOn && st.shows('home.rideRequest') && !mains.any((m) => m.kind == 'services'))
        CategoryEntry(id: '__ride', label: st.tx('home.rideCategory', 'مشاوير'), icon: Icons.local_taxi_rounded),
      if (st.enableJobs && st.shows('home.jobs') && !mains.any((m) => m.kind == 'jobs'))
        CategoryEntry(id: '__jobs', label: st.tx('home.jobsCategory', 'وظائف'), icon: Icons.work_rounded),
    ];
    void onCategory(String id) {
      if (id == '__ride') {
        showRideChooser(context, st);
      } else if (id == '__jobs') {
        Navigator.push(context, stateRoute(st, () => JobsPage(st)));
      } else {
        st.setCategory(id);
      }
    }

    // الجزء العلوي: ترتيبه وظهوره من الإدارة (home.sections)، وأعلام الإخفاء القديمة تبقى سارية فوقه.
    // معالم الدولة مكان البنر إن لم ترفع الإدارة صورة.
    final land = st.homeBannerImageUrl.isEmpty ? landmarksBanner(context, st) : null;
    Widget boardOf(AdBoard b) => Padding(
          key: ValueKey(b.id),
          padding: EdgeInsets.symmetric(horizontal: b.shape == 'wide' ? 0 : st.homeSideMargin),
          child: AdBoardView(st: st, board: b),
        );
    final sections = <String, Widget? Function()>{
        'search': () => SliverToBoxAdapter(
          child: EditableRegion(
            st: st,
            spec: EditSpecs.homeHeader,
            child: slimSearch ? Padding(
              padding: EdgeInsets.fromLTRB(st.homeSideMargin, fine('homeStack'), st.homeSideMargin, 2),
              child: _searchRow(context),
            ) : Container(
            margin: EdgeInsets.fromLTRB(st.homeSideMargin, fine('homeStack'), st.homeSideMargin, 0),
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
              borderRadius: BorderRadius.circular(st.homeSearchRadius),
              boxShadow: [
                BoxShadow(
                    color: context.palette.primary.withValues(alpha: 0.28),
                    blurRadius: fine('homeBoxShadow'),
                    offset: const Offset(0, 8)),
              ],
            ),
            child: SurfaceClip(
              surfaceKey: 'homeHeader',
              radius: st.homeSearchRadius,
              child: Padding(
              padding: EdgeInsets.fromLTRB(fine('homeBoxSide'), st.homeSearchPadding, fine('homeBoxSide'), st.homeSearchPadding + 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (fineOn('homeLogoShow') || fineOn('homeTitleShow'))
                    Row(
                      children: [
                        if (fineOn('homeLogoShow')) ...[AppLogo(st: st, size: fine('homeLogo')), const SizedBox(width: 8)],
                        if (fineOn('homeTitleShow'))
                          Expanded(
                            child: RawText(st.appName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: fineColor('homeTitleColor') ?? Colors.white, fontSize: fine('homeTitle'), fontWeight: FontWeight.w900)),
                          ),
                      ],
                    ),
                  if (fineOn('homeSubShow'))
                    Text(st.tx('home.subtitle', 'تصفح أحدث العروض في جميع مناطق المملكة'),
                        style: TextStyle(color: fineColor('homeSubColor') ?? Colors.white70, fontSize: fine('homeSub'))),
                  if (fineOn('homeFieldShow') || fineOn('homeMapShow') || fineOn('homeFilterShow')) ...[
                    SizedBox(height: fine('homeBoxGap')),
                    _searchRow(context),
                  ],
                ],
              ),
            ),
            ),
          ),
          ),
        ),
        'announcement': () => st.announcement.isEmpty ? null :
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: Color.alphaBlend(context.palette.gold.withValues(alpha: 0.12), context.palette.card),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: context.palette.gold.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.campaign_rounded, color: context.palette.gold),
                    const SizedBox(width: 8),
                    Expanded(
                      child: RawText(st.announcement,
                          style: TextStyle(
                              color: context.palette.ink,
                              fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        'banner': () => !st.shows('home.banner') ? null : st.homeBanners.isNotEmpty ?
          SliverToBoxAdapter(
            child: EditableRegion(
              st: st,
              spec: EditSpecs.banner,
              child: Padding(
                padding: EdgeInsets.only(top: st.homeGap),
                child: Opacity(opacity: st.bannerOpacity, child: HomeBannerCarousel(st: st)),
              ),
            ),
          )
        : !st.homeBannerActive ? null : st.homeBannerImageUrl.isEmpty && land != null ?
          SliverToBoxAdapter(
            child: EditableRegion(
              st: st,
              spec: EditSpecs.banner,
              child: Padding(
                padding: EdgeInsets.fromLTRB(st.homeSideMargin, st.homeGap, st.homeSideMargin, 0),
                child: Opacity(opacity: st.bannerOpacity, child: land),
              ),
            ),
          )
        :
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(st.homeSideMargin, st.homeGap, st.homeSideMargin, 0),
            child: Opacity(
              opacity: st.bannerOpacity,
              child: ClipRRect(
              borderRadius: BorderRadius.circular(st.bannerRadius),
              child: Stack(
                children: [
                  NetworkPhoto(
                    url: st.homeBannerImageUrl.isNotEmpty
                        ? st.homeBannerImageUrl
                        : AppImages.homeBanner,
                    height: homeBannerHeight(context, st),
                    width: double.infinity,
                  ),
                  Container(
                    height: homeBannerHeight(context, st),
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
                    top: 8,
                    bottom: 8,
                    left: 90,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (st.homeBannerBadge.isNotEmpty) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: context.palette.gold,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(st.homeBannerBadge,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold)),
                          ),
                          const SizedBox(height: 8),
                        ],
                        Text(
                          st.homeBannerTitle,
                          maxLines: homeBannerHeight(context, st) < 140 ? 2 : 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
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
        ),
        'mains': () => mains.isEmpty ? null : SliverToBoxAdapter(child: EditableRegion(st: st, spec: EditSpecs.categories, child: MainTabs(st))),
        'categories': () => !st.shows('home.categories') ? null :
        SliverToBoxAdapter(
          // الأقسام في مستطيل بارز مع «عرض الكل» وطلب السيارة ضمنها.
          child: EditableRegion(
            st: st,
            spec: EditSpecs.categories,
            child: (main != null && main.subStyle.isNotEmpty ? main.subStyle : fineText('catStyle')) == 'strip'
                ? CategoryStrip(
                    entries: entries,
                    looks: main?.subLookOf,
                    selectedId: st.catId,
                    shape: st.categoryIconShape,
                    margin: EdgeInsets.fromLTRB(st.homeSideMargin, fine('homeStack'), st.homeSideMargin, 2),
                    onSelect: onCategory,
                  )
                : CategoriesPanel(
                    size: st.categoryIconSize,
                    shape: st.categoryIconShape,
                    selectedId: st.catId,
                    spacing: st.categorySpacing,
                    padding: st.categoryPanelPadding,
                    radius: st.categoryPanelRadius,
                    margin: EdgeInsets.fromLTRB(st.homeSideMargin, fine('homeStack'), st.homeSideMargin, 2),
                    entries: entries,
                    onSelect: onCategory,
                  ),
          ),
        ),
        // لوحات إعلانات الإدارة أعلى الصفحة، تتحرك مع الإعلانات.
        'boards': () {
          final boards = boardsIn(st, 'home', section: main?.id);
          return boards.isEmpty ? null : SliverToBoxAdapter(child: Column(children: [for (final b in boards) boardOf(b)]));
        },
        // مربعات أضافتها الإدارة بوجهات تختارها.
        'tiles': () {
          final tiles = [for (final t in st.control.tiles) if (t.place == 'home' && st.linkOn(t.target, t.value)) t];
          return tiles.isEmpty
              ? null
              : SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(st.homeSideMargin, st.homeGap, st.homeSideMargin, 0),
                    child: CustomTilesGrid(st: st, tiles: tiles),
                  ),
                );
        },
        // «انضم كشريك»: يفتح صفحة تقديم حساب الأعمال. مخفية حتى تُظهرها الإدارة، ولا تظهر لمن قدّم.
        'partners': () => !st.liveMode || !st.shows('home.partners') || !st.may('becomePartner') || st.partnerStatus != 'none' ? null :
        SliverToBoxAdapter(
          child: EditableRegion(st: st, spec: EditSpecs.partners, child: _PartnersCard(st: st)),
        ),
    };
    // الثابت: الأقسام والبحث (والبنر إن اختارته الإدارة أعلى الصفحة). والبقية تتحرك مع الإعلانات.
    final bannerOnTop = fineText('homeBannerSpot') == 'top';
    final order = [for (final x in st.control.visibleIds('home.sections')) if (main == null || special || !main.hideParts.contains(x)) x];
    // البنر العلوي مباشرة تحت الشريط، ويختفي دائماً عند النزول حتى لا يأخذ من مساحة الإعلانات.
    if (bannerOnTop && order.remove('banner')) order.insert(0, 'banner');
    bool stays(String id) => id == 'mains' || id == 'categories' || id == 'search' || (id == 'banner' && bannerOnTop);
    final fold = fineText('homeFold');
    bool folds(String id) => id == 'banner' || (id != 'search' ? fold != 'none' : fold == 'all');
    List<Widget> build(bool Function(String id) want) => [
          for (final id in order)
            // المفتاح يبقي خانة البحث وما كُتب فيها عند طي ما فوقها.
            if (want(id)) if (sections[id]?.call() case final sliver?) SliverPadding(key: ValueKey(id), padding: EdgeInsets.zero, sliver: sliver),
        ];
    final bannerSliver = bannerOnTop || !order.contains('banner') ? null : sections['banner']!();
    // في معاينة البنر من الاستوديو يظهر أول القائمة.
    // في الشبكة لا يقطع البنر صفاً في وسطه.
    final columns = main != null && main.grid ? main.columns : 1;
    final bannerAfter = min(items.length, st.previewFocus == 'banner' ? 0 : (fine('homeBannerAfter') / columns).ceil() * columns);
    final side = fine('homeListSide');
    // تصل الإعلانات إلى حافة الشريط السفلي حول زر الإضافة، ولا تمر خلف أسماء التبويبات.
    final covered = MediaQuery.paddingOf(context).bottom;
    final bar = LuxNavBar.bare ? 0.0 : min(covered, LuxNavBar.footprint(context, st));
    final under = covered - bar;
    Widget cards(int from, int to, {bool last = false}) => SliverPadding(
          padding: EdgeInsets.fromLTRB(side, from == 0 ? 4 : st.listingCardSpacing, side, last ? 8 + under : 0),
          sliver: columns > 1
              ? SliverMainAxisGroup(slivers: [
                  ProductGrid(st: st, items: items.sublist(from, to), columns: columns, side: side),
                  if (last) SliverToBoxAdapter(child: LoadMoreFooter(st: st)),
                ])
              : SliverList.separated(
            itemCount: to - from + (last ? 1 : 0),
            separatorBuilder: (_, __) => SizedBox(height: st.listingCardSpacing),
            // التذييل داخل القائمة ليُبنى عند الوصول إليه فقط.
            itemBuilder: (context, i) => from + i == to
                ? LoadMoreFooter(st: st)
                : ListingCard(
                    st: st,
                    item: items[from + i],
                    onTap: () => Navigator.push(context, stateRoute(st, () => ListingDetailPage(st, items[from + i]))),
                  ),
          ),
        );
    // ما يقطع قائمة الإعلانات: البنر إن كان بينها، ثم لوحات الإعلانات كل منها بعد عددها. في الشبكة لا يُقطع صف في وسطه.
    final between = <int, List<Widget>>{};
    int row(int n) => (n / columns).ceil() * columns;
    if (bannerSliver != null) between[bannerAfter] = [bannerSliver];
    for (final b in boardsIn(st, 'list', section: main?.id)) {
      for (var at = row(b.after), n = 0; at <= items.length && n < 30; at += row(b.every), n++) {
        (between[at] ??= []).add(SliverToBoxAdapter(child: boardOf(b)));
        if (b.every == 0) break;
      }
    }
    final cuts = ({0, ...between.keys}.toList())..sort();
    // زر الوسط هنا سلة، وصاحب المتجر يصل لأصنافه من جوار عدد الإعلانات.
    final storeHere = main != null && main.cart && st.hasStore;
    // الإعلانات.
    final listSlivers = <Widget>[
        ...build((id) => !stays(id) && id != 'banner'),
        if (items.isEmpty && bannerSliver != null) bannerSliver,
        if (main != null && st.wantsStores) SliverToBoxAdapter(child: StoreStrip(st: st, section: main, side: side)),
        if (fineOn('homeListShow') || st.hasSearch || storeHere) SliverToBoxAdapter(
          child: EditableRegion(
            st: st,
            spec: EditSpecs.listingsTitle,
            child: Padding(
            padding: EdgeInsets.fromLTRB(side + 2, 6, side + 2, 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    '${st.tx('home.listingsTitle', 'الإعلانات المتاحة')} (${st.resultCount(items.length)})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: fine('homeListText'), fontWeight: FontWeight.w800, color: context.tint('homeListInk') ?? context.palette.ink),
                  ),
                ),
                if (storeHere && !st.hasSearch)
                  TextButton.icon(
                    onPressed: () => Navigator.push(context, stateRoute(st, () => StoreManagerPage(st, ownerId: st.currentUserId))),
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    icon: const Icon(Icons.storefront_rounded, size: 18),
                    label: const Text('إدارة المتجر'),
                  ),
                if (st.hasSearch)
                  TextButton.icon(
                    onPressed: st.clearFilters,
                    icon: const Icon(Icons.clear_all_rounded, size: 18),
                    label: const Text('مسح التصفية'),
                  ),
              ],
            ),
          ),
          ),
        ),
        if (items.isEmpty && (st.marketLoading || st.searching))
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Center(child: CircularProgressIndicator()),
          )
        else if (items.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                        st.marketError != null || st.searchError != null
                            ? Icons.wifi_off_rounded
                            : Icons.search_off_rounded,
                        size: 56,
                        color: context.palette.muted),
                    const SizedBox(height: 10),
                    Text(
                        st.marketError ??
                            st.searchError ??
                            (st.listings.isEmpty
                                ? 'لا توجد إعلانات بعد — كن أول من ينشر'
                                : 'لا توجد إعلانات مطابقة لخيارات البحث الحالية'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: context.palette.muted, fontSize: 15)),
                    if (st.marketError != null || st.searchError != null) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: st.refreshAll,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('إعادة المحاولة'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          )
        else ...[
          if (st.searching) const SliverToBoxAdapter(child: LinearProgressIndicator(minHeight: 2)),
          for (final (i, at) in cuts.indexed) ...[
            for (final w in between[at] ?? const <Widget>[]) w,
            if (i == cuts.length - 1) cards(at, items.length, last: true) else cards(at, cuts[i + 1]),
          ],
        ],
    ];

    // مثبّت (افتراضياً): الشريط والبحث والبنر والأقسام ثابتة، والإعلانات فقط تتحرك.
    if (st.homePinnedTop || special) {
      final mq = MediaQuery.of(context);
      final barH = mq.padding.top + _HomeTopPill.barHeight(context, st);
      return Padding(padding: EdgeInsets.only(bottom: bar), child: Column(
        children: [
          SizedBox(
            height: barH,
            child: Stack(
              children: [
                // بلا const حتى تتغير الضبابية فور وصول إعداد جديد.
                // ignore: prefer_const_constructors
                Positioned.fill(child: topBarFull ? TopBarBody() : GlassBar()),
                Padding(
                  padding: EdgeInsets.fromLTRB(fine('topSide'), mq.padding.top, fine('topSide'), topBarDrop),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _HomeTopPill(st: st, onOpenProfile: onOpenProfile),
                  ),
                ),
              ],
            ),
          ),
          // إذا كانت الشاشة قصيرة جداً يمكن تمرير الجزء العلوي داخل حدوده بدل أن يُقص.
          Expanded(
            child: special ? Column(children: [
              if (order.contains('mains')) MainTabs(st),
              Expanded(child: MainSectionBody(key: ValueKey(main.id), st: st, section: main, bottom: under)),
            ]) : HomeStage(
              top: (folded) => ConstrainedBox(
                constraints: BoxConstraints(maxHeight: max(0.0, (mq.size.height - barH) * 0.7)),
                child: CustomScrollView(
                  shrinkWrap: true,
                  primary: false,
                  physics: const ClampingScrollPhysics(),
                  slivers: build((id) => stays(id) && !(folded && folds(id))),
                ),
              ),
              list: AppRefresh(
                onRefresh: refresh,
                child: CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: listSlivers),
              ),
            ),
          ),
        ],
      ));
    }
    return Padding(padding: EdgeInsets.only(bottom: bar), child: AppRefresh(
      onRefresh: refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverAppBar(
          pinned: true,
          automaticallyImplyLeading: false,
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          toolbarHeight: _HomeTopPill.barHeight(context, st),
          titleSpacing: fine('topSide'),
          centerTitle: false,
          systemOverlayStyle: Theme.of(context).brightness == Brightness.dark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark,
          // ignore: prefer_const_constructors
          flexibleSpace: topBarFull ? TopBarBody() : GlassBar(),
          // شريط علوي فاخر ثابت: يمتد قليلاً أعلى وأسفل دائرة الصورة الشخصية،
          // وفيه الاسم والجرس والمحفظة، مع شارة التوثيق على الصورة.
          title: _HomeTopPill(st: st, onOpenProfile: onOpenProfile),
        ),
          ...build(stays),
          ...listSlivers,
        ],
      ),
    ));
  }
}

class _PartnersCard extends StatelessWidget {
  final HarajState st;
  const _PartnersCard({required this.st});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(st.homeSideMargin, st.homeGap, st.homeSideMargin, 0),
      child: Material(
        color: Color.alphaBlend(p.gold.withValues(alpha: 0.12), p.card),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: p.gold.withValues(alpha: 0.5)),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          minTileHeight: 56,
          leading: AppIcon(Icons.handshake_rounded, color: p.gold, size: 32),
          title: Text(
            st.tx('home.partnersCta', 'انضم كشريك: سائق · تاجر · معرض · مكتب عقار · فندق'),
            style: TextStyle(color: p.ink, fontWeight: FontWeight.w800, height: 1.4),
          ),
          trailing: Icon(Icons.chevron_left_rounded, color: p.muted),
          onTap: () async {
            if (!await ensureSignedIn(context, st) || !context.mounted) return;
            await Navigator.push(context, stateRoute(st, () => BusinessModePage(st)));
            await st.refreshAccountStatus();
          },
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

/// بطاقة إعلان احترافية: صورة كبيرة بعدد الصور، شارات (مميز، مزاد، إيجار، فيديو)،
/// السعر بارز، الموقع والمسافة والوقت، البائع وتوثيقه، والمشاهدات والتعليقات والتفاعلات.
/// المقاسات وما يظهر فيها يتحكم به تطبيق الإدارة (بطاقات الإعلانات).
class ListingCard extends StatelessWidget {
  final ListingItem item;
  final VoidCallback onTap;
  final HarajState? st;

  const ListingCard({super.key, required this.item, required this.onTap, this.st});

  static String ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'الآن';
    if (d.inMinutes < 60) return 'قبل ${d.inMinutes} د';
    if (d.inHours < 24) return 'قبل ${d.inHours} س';
    if (d.inDays < 30) return 'قبل ${d.inDays} يوم';
    return 'قبل ${(d.inDays / 30).floor()} شهر';
  }

  static String compact(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(n >= 10000 ? 0 : 1)}k' : '$n';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = st;
    final imageH = s?.listingImageHeight ?? 200;
    final radius = s?.listingCardRadius ?? 20;
    final showSeller = s?.listingShowSeller ?? true;
    final showStats = s?.listingShowStats ?? true;
    final photos = item.allImages.length;
    final me = s?.userLocation;
    final distanceKm = (s?.listingShowDistance ?? true) && me != null && item.location != null
        ? me.distanceTo(item.location!) / 1000
        : null;
    final auction = item.auction;
    final price = item.priceLabel(item.displayPrice);
    Widget badge(String label, Color color, IconData icon) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(10),
            boxShadow: [BoxShadow(color: color.withValues(alpha: 0.4), blurRadius: 8, offset: const Offset(0, 3))],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 13, color: Colors.white),
            const SizedBox(width: 3),
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
          ]),
        );
    Widget glass(Widget child) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(10)),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
            child: IconTheme.merge(data: const IconThemeData(color: Colors.white, size: 13), child: child),
          ),
        );
    Widget stat(IconData icon, String text) => Padding(
          padding: const EdgeInsetsDirectional.only(end: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 14, color: p.muted),
            const SizedBox(width: 3),
            Text(text, style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w600)),
          ]),
        );
    final place = [item.district, item.gov].where((x) => x.trim().isNotEmpty).join('، ');
    if (!(s?.listingCardLarge ?? false)) {
      return _CompactListingCard(item: item, st: s, onTap: onTap, place: place, distanceKm: distanceKm, radius: radius);
    }
    return MotionBox(
      radius: radius,
      child: Material(
      color: p.card,
      borderRadius: BorderRadius.circular(radius),
      elevation: item.isFeatured ? 3 : 0,
      shadowColor: item.isFeatured ? p.gold.withValues(alpha: 0.5) : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: item.isFeatured ? p.gold : p.border, width: item.isFeatured ? 1.6 : 1),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 16, offset: const Offset(0, 6))],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: imageH,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    NetworkPhoto(url: item.primaryImage, height: imageH, width: double.infinity),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0, 0.55, 1],
                          colors: [Colors.black.withValues(alpha: 0.18), Colors.transparent, Colors.black.withValues(alpha: 0.55)],
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      top: 10,
                      start: 10,
                      end: 10,
                      child: Row(
                        children: [
                          Expanded(
                            child: Wrap(spacing: 6, runSpacing: 6, children: [
                              if (item.status == 'paused') badge('مخفي', p.muted, Icons.visibility_off_rounded),
                              if (item.status == 'hidden') badge('أخفاه المشرف', p.danger, Icons.block_rounded),
                              if (item.isFeatured) badge('مميز', p.gold, Icons.workspace_premium_rounded),
                              if (item.isAuction) _AuctionBadge(st: s, item: item, child: badge('مزاد', p.danger, Icons.gavel_rounded)),
                              if (item.isRental) badge(item.rentalPeriod.isNotEmpty ? 'إيجار ${item.rentalLabel}' : 'إيجار', p.primaryLight, Icons.key_rounded),
                            ]),
                          ),
                          if (item.videoUrl.isNotEmpty)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 6),
                              child: glass(const Icon(Icons.play_circle_fill_rounded)),
                            ),
                          if (photos > 1)
                            glass(Row(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(Icons.photo_library_rounded),
                              const SizedBox(width: 3),
                              Text('$photos'),
                            ])),
                          // النقاط الثلاث في طرف الإعلان.
                          if (s != null && s.liveMode && s.shows('listing.menu')) ...[
                            const SizedBox(width: 6),
                            ListingActionsButton(st: s, item: item, onImage: true),
                          ],
                        ],
                      ),
                    ),
                    if (s != null && TopBidderChip.shows(item))
                      PositionedDirectional(
                        top: 48,
                        start: 10,
                        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 190), child: TopBidderChip(st: s, item: item)),
                      ),
                    PositionedDirectional(
                      bottom: 10,
                      start: 10,
                      end: 10,
                      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Flexible(child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [p.primaryDark, p.primary]),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 8)],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (auction != null)
                              Text(auction.bidCount > 0 ? 'أعلى مزايدة' : 'يبدأ من',
                                  style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w700)),
                            FittedBox(fit: BoxFit.scaleDown, child: Text(price, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w900))),
                          ],
                        ),
                      )),
                      if (item.condition.isNotEmpty) ...[
                        const Spacer(),
                        const SizedBox(width: 8),
                        glass(Text(item.conditionLabel)),
                      ],
                      ]),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RawText(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: s?.listingTitleSize ?? 15.5, fontWeight: FontWeight.w800, color: p.ink, height: 1.3),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(Icons.place_rounded, size: 15, color: p.primary),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            [if (place.isNotEmpty) place, if (distanceKm != null) distanceKm < 1 ? 'قريب منك' : 'على بعد ${distanceKm.toStringAsFixed(distanceKm < 10 ? 1 : 0)} كم']
                                .join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: p.muted, fontSize: 12.5),
                          ),
                        ),
                        Icon(Icons.schedule_rounded, size: 14, color: p.muted),
                        const SizedBox(width: 3),
                        Text(ago(item.bumpedAt), style: TextStyle(color: p.muted, fontSize: 11.5)),
                      ],
                    ),
                    if (showSeller || showStats) ...[
                      const SizedBox(height: 10),
                      Divider(height: 1, color: p.border),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (showSeller) ...[
                            AppAvatar(source: item.sellerAvatar, name: item.seller, radius: 12),
                            const SizedBox(width: 6),
                            Flexible(
                              child: RawText(item.seller,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: p.ink, fontSize: 12.5, fontWeight: FontWeight.w700)),
                            ),
                            if (item.sellerVerified) ...[
                              const SizedBox(width: 3),
                              Icon(Icons.verified_rounded, size: 15, color: p.verifiedBlue),
                            ],
                          ],
                          const Spacer(),
                          if (showStats) ...[
                            if (item.views > 0) stat(Icons.visibility_outlined, compact(item.views)),
                            if (item.commentsCount > 0) stat(Icons.mode_comment_outlined, compact(item.commentsCount)),
                            if (item.reactionsTotal > 0) stat(Icons.favorite_border_rounded, compact(item.reactionsTotal)),
                          ],
                        ],
                      ),
                    ],
                  ],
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

/// شارة «مزاد»: مطرقتها تتحرك ما دام يعمل، وضغطها يفتح سجل المزايدين.
class _AuctionBadge extends StatelessWidget {
  final HarajState? st;
  final ListingItem item;
  final Widget child;
  const _AuctionBadge({required this.st, required this.item, required this.child});

  @override
  Widget build(BuildContext context) {
    final s = st;
    final swing = HammerSwing(active: item.auction?.isRunning ?? false, child: child);
    if (s == null || item.auction == null) return swing;
    return GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => openAuction(context, s, item), child: swing);
  }
}

/// شريحة إعلان مختصرة: الصورة، ثم العنوان فالسعر فالموقع، وسطر أخير للوقت والحالة والتفاعل.
class _CompactListingCard extends StatelessWidget {
  final ListingItem item;
  final HarajState? st;
  final VoidCallback onTap;
  final String place;
  final double? distanceKm;
  final double radius;
  const _CompactListingCard(
      {required this.item, required this.st, required this.onTap, required this.place, required this.distanceKm, required this.radius});

  static String _left(Duration d) => d.inDays > 0
      ? 'باقي ${d.inDays} يوم'
      : d.inHours > 0
          ? 'باقي ${d.inHours} س'
          : 'باقي ${max(1, d.inMinutes)} د';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = st;
    final auction = item.auction;
    final photos = item.allImages.length;
    final imageW = min(fine('cardPhoto'), MediaQuery.sizeOf(context).width * 0.42);
    final gap = SizedBox(height: fine('cardGap'));
    final pad = fine('cardPad');
    final line = fine('cardLine');
    final menu = s != null && s.liveMode && s.shows('listing.menu');
    final small = TextStyle(color: p.muted, fontSize: fine('cardFacts'), height: 1.3, fontWeight: FontWeight.w600);
    final badges = <Widget>[
      if (item.status == 'paused') _Badge(label: 'مخفي', color: p.muted, icon: Icons.visibility_off_rounded),
      if (item.status == 'hidden') _Badge(label: 'أخفاه المشرف', color: p.danger, icon: Icons.block_rounded),
      if (item.isFeatured) _Badge(label: 'مميز', color: p.gold, icon: Icons.workspace_premium_rounded),
      if (item.isAuction)
        _AuctionBadge(st: s, item: item, child: _Badge(label: 'مزاد', color: p.danger, icon: Icons.gavel_rounded))
      else if (item.isRental)
        _Badge(label: 'إيجار', color: p.primary, icon: Icons.key_rounded),
    ];
    final bidder = s != null && TopBidderChip.shows(item);
    Widget fact(IconData icon, String text) => Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13, color: p.muted),
          const SizedBox(width: 3),
          Text(text, style: small),
        ]);
    final seller = s?.listingShowSeller ?? true;
    // المشاهدات والتعليقات بجوار البائع، أو مع الوقت والحالة إن أُخفي.
    final stats = [
      if (s?.listingShowStats ?? true) ...[
        if (item.views > 0) fact(Icons.visibility_outlined, ListingCard.compact(item.views)),
        if (item.commentsCount > 0) fact(Icons.mode_comment_outlined, ListingCard.compact(item.commentsCount)),
      ],
    ];
    final km = distanceKm;
    final location = [
      if (place.isNotEmpty && fineOn('cardPlaceShow')) place,
      if (km != null) km < 1 ? 'قريب منك' : '${km.toStringAsFixed(km < 10 ? 1 : 0)} كم',
    ].join(' • ');
    final time = !fineOn('cardTimeShow')
        ? null
        : auction != null && auction.isRunning
            ? fact(Icons.timer_outlined, _left(auction.remaining))
            : fact(Icons.schedule_rounded, ListingCard.ago(item.bumpedAt));
    final state = fineOn('cardStateShow') && item.condition.isNotEmpty ? fact(Icons.sell_outlined, item.conditionLabel) : null;
    // الأسطر المختصرة تجمع الوقت مع السعر والحالة مع الموقع. مع الخط الكبير أو الشاشة الضيقة تعود كل معلومة لسطرها.
    final room = MediaQuery.sizeOf(context).width - imageW - fine('homeListSide') * 2 - pad * 2;
    final dense = fineText('cardPlan') == 'dense' && room >= MediaQuery.textScalerOf(context).scale(205);
    final photoEnd = fineText('cardSide') == 'end';
    final below = [
      if (!dense || location.isEmpty) ...[
        if (time != null && !dense) time,
        if (state != null) state,
      ],
      if (!seller) ...stats,
    ];
    return MotionBox(
      radius: radius,
      child: Material(
        color: p.card.withValues(alpha: p.card.a * fine('cardOpacity')),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: line == 0 && !item.isFeatured
              ? BorderSide.none
              : BorderSide(color: item.isFeatured ? p.gold : context.tint('cardLineInk') ?? p.border, width: item.isFeatured ? max(1.6, line) : line),
        ),
        elevation: fine('cardShadow') + (item.isFeatured ? 2 : 0),
        shadowColor: item.isFeatured ? p.gold.withValues(alpha: 0.5) : Colors.black26,
        surfaceTintColor: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Stack(children: [
            // الصورة بارتفاع البيانات مهما كبر الخط.
            PositionedDirectional(
              start: photoEnd ? null : 0,
              end: photoEnd ? 0 : null,
              top: 0,
              bottom: 0,
              width: imageW,
              child: Stack(fit: StackFit.expand, children: [
                NetworkPhoto(url: item.primaryImage, width: imageW),
                if (badges.isNotEmpty)
                  PositionedDirectional(top: 7, start: 5, end: 5, child: Wrap(spacing: 4, runSpacing: 4, children: badges)),
                if (bidder) PositionedDirectional(bottom: 6, start: 5, end: 5, child: TopBidderChip(st: s, item: item)),
                if (!bidder && (photos > 1 || item.videoUrl.isNotEmpty))
                  PositionedDirectional(
                    bottom: 7,
                    start: 7,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(9)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (item.videoUrl.isNotEmpty) const Icon(Icons.play_circle_fill_rounded, size: 14, color: Colors.white),
                        if (photos > 1) ...[
                          if (item.videoUrl.isNotEmpty) const SizedBox(width: 4),
                          const Icon(Icons.photo_library_rounded, size: 12, color: Colors.white),
                          const SizedBox(width: 3),
                          Text('$photos', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                        ],
                      ]),
                    ),
                  ),
              ]),
            ),
            Container(
              constraints: BoxConstraints(minHeight: fine('cardMin')),
              padding: EdgeInsetsDirectional.fromSTEB(photoEnd ? pad + 2 : imageW + pad + 2, pad, pad + 2 + (photoEnd ? imageW : 0), pad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: RawText(
                        item.title,
                        maxLines: fine('cardTitleLines').round(),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: s?.listingTitleSize ?? 15.5, fontWeight: FontWeight.w800, color: p.ink, height: 1.3),
                      ),
                    ),
                    if (menu) SizedBox(width: 34, height: 24, child: ListingActionsButton(st: s, item: item, color: p.muted)),
                  ]),
                  gap,
                  Row(children: [
                    Expanded(
                      child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(item.priceLabel(item.displayPrice),
                          maxLines: 1,
                          style: TextStyle(color: context.tint('cardPriceInk') ?? p.primary, fontSize: fine('cardPrice'), height: 1.3, fontWeight: FontWeight.w900)),
                      OldPrice(item, size: fine('cardPrice') * 0.72),
                      if (SaleTag.shows(item)) ...[const SizedBox(width: 6), SaleTag(item)],
                      if (auction != null) ...[
                        const SizedBox(width: 6),
                        Text(auction.bidCount > 0 ? 'أعلى مزايدة' : 'يبدأ من', style: small),
                      ],
                    ]),
                      ),
                    ),
                    if (dense && time != null) ...[const SizedBox(width: 6), time],
                  ]),
                  if (location.isNotEmpty) ...[
                    gap,
                    Row(children: [
                      Icon(Icons.place_rounded, size: 15, color: p.danger),
                      const SizedBox(width: 3),
                      Expanded(
                        child: RawText(location,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: small.copyWith(color: p.ink, fontSize: fine('cardPlace'))),
                      ),
                      if (dense && state != null) ...[const SizedBox(width: 6), state],
                    ]),
                  ],
                  if (below.isNotEmpty) ...[gap, Wrap(spacing: 10, runSpacing: 4, children: below)],
                  if (seller) ...[
                    gap,
                    Row(children: [
                      AppAvatar(source: item.sellerAvatar, name: item.seller, radius: 9),
                      const SizedBox(width: 5),
                      Flexible(child: RawText(item.seller, maxLines: 1, overflow: TextOverflow.ellipsis, style: small)),
                      if (item.sellerVerified) ...[
                        const SizedBox(width: 3),
                        Icon(Icons.verified_rounded, size: 14, color: p.verifiedBlue),
                      ],
                      for (final x in stats) ...[const SizedBox(width: 8), x],
                    ]),
                  ],
                ],
              ),
            ),
          ]),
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

  @override
  void initState() {
    super.initState();
    // أحدث نسخة من السيرفر (السعر، الحالة، المزاد، المشاهدات).
    if (widget.st.liveMode) {
      widget.st.fetchListing(widget.item.id).then((_) {}, onError: (Object _) {});
    }
  }

  /// أزرار أسفل الصفحة لغير صاحب الإعلان بترتيب الإدارة.
  List<String> _actions(ListingItem item) => [
        for (final id in widget.st.control.visibleIds('details.actions'))
          // العفش والسيارات لها «عروض النقل» داخل الإعلان، فلا نكرر الزر هنا.
          if (switch (id) {
            'request' => item.isAuction || widget.st.may('buy'),
            'chat' => widget.st.may('askSeller'),
            _ => true,
          } && (id != 'transport' ||
              (!item.isRental && widget.st.enableShipping && item.categoryId != 'furniture' && item.categoryId != 'cars')))
            id,
      ];

  @override
  Widget build(BuildContext context) {
    final item = widget.st.resolveListing(widget.item);
    final own = widget.st.isOwnListing(item);
    final sections = widget.st.control.visibleIds('details.sections');
    // السعر والموقع وصاحب الإعلان في بطاقة واحدة، ما لم تفصلها الإدارة.
    final summary = setting('listing.summaryCard', true);

    return Scaffold(
      appBar: AppBar(
        title: const Text('تفاصيل الإعلان'),
        actions: [
          if (widget.st.shows('listing.share'))
          IconButton(
            tooltip: 'مشاركة الإعلان',
            icon: const Icon(Icons.share_outlined),
            onPressed: () => shareListing(context, widget.st, item),
          ),
          // النقاط الثلاث: التعديل والإخفاء والتمييز والمزاد والحذف لصاحب الإعلان، والإبلاغ لغيره.
          if (widget.st.liveMode)
            ListingActionsButton(
              st: widget.st,
              item: item,
              inDetails: true,
              onChanged: () {
                if (!mounted) return;
                final gone = widget.st.knownListing(item.id) == null && !widget.st.myListings.any((l) => l.id == item.id);
                if (gone) {
                  Navigator.maybePop(context);
                } else {
                  setState(() {});
                }
              },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 100),
        children: [
          ListingGallery(
            key: ValueKey('gallery-${item.id}'),
            item: item,
            showVideo: sections.contains('video'),
            badges: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (item.isFeatured) _Badge(label: 'مميز', color: context.palette.gold, icon: Icons.star_rounded),
                if (item.isAuction)
                  _AuctionBadge(st: widget.st, item: item, child: _Badge(label: 'مزاد', color: context.palette.danger, icon: Icons.gavel_rounded)),
                if (TopBidderChip.shows(item))
                  ConstrainedBox(constraints: const BoxConstraints(maxWidth: 200), child: TopBidderChip(st: widget.st, item: item)),
                if (item.isRental)
                  _Badge(
                      label: item.rentalPeriod.isNotEmpty ? 'إيجار ${item.rentalLabel}' : 'إيجار',
                      color: context.palette.primaryLight,
                      icon: Icons.apartment_rounded),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: fine('detPad'), vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ..._spaced(fine('detGap'), [
                  for (final part in sections)
                  if (!summary || (part != 'seller' && part != 'location'))
                  switch (part) {
                    'title' => [
                RawText(
                  item.title,
                  style: TextStyle(
                    fontSize: fine('detTitle'),
                    fontWeight: FontWeight.w800,
                    color: context.tint('detTitleColor') ?? context.palette.ink,
                    height: 1.35,
                  ).fineFont('det'),
                ),
                      ],
                    'price' when summary => [
                ListingSummaryCard(st: widget.st, item: item, location: sections.contains('location'), seller: sections.contains('seller')),
                      ],
                    'price' => [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: context.tint('detPriceBg') ?? context.palette.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(min(14, fine('detCardRadius'))),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.payments_outlined,
                          color: context.palette.primary),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          item.priceLabel(item.sale?.price ?? item.priceSar),
                          style: TextStyle(
                            fontSize: fine('detPrice'),
                            fontWeight: FontWeight.w800,
                            color: context.tint('detPriceInk') ?? context.palette.primary,
                          ),
                        ),
                      ),
                      if (item.sale != null) Flexible(child: OldPrice(item, size: 14)),
                      if (SaleTag.shows(item)) ...[const SizedBox(width: 8), SaleTag(item, size: 12)],
                    ],
                  ),
                ),
                      ],
                    'seller' => [
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: item.sellerId.isEmpty || !widget.st.liveMode
                      ? null
                      : () => Navigator.push(
                            context,
                            stateRoute(
                              widget.st,
                              () => UserProfilePage(widget.st,
                                  userId: item.sellerId, name: item.seller, avatar: item.sellerAvatar),
                            ),
                          ),
                  child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        AppAvatar(
                          source: widget.st.isOwnListing(item)
                              ? widget.st.avatarSource
                              : item.sellerAvatar,
                          name: item.seller,
                          radius: fine('detAvatar'),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: RawText(item.seller,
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
                        if (item.sellerId.isNotEmpty && widget.st.liveMode)
                          Icon(Icons.chevron_left_rounded, color: context.palette.muted),
                      ],
                    ),
                  ),
                ),
                ),
                      ],
                    'location' => [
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
                      ],
                    'description' => [
                Text('وصف الإعلان', style: TextStyle(fontSize: fine('detHead'), fontWeight: FontWeight.w700, color: context.tint('detHeadInk'))),
                const SizedBox(height: 8),
                RawText(
                  item.description,
                  style: TextStyle(
                      fontSize: fine('detDesc'), color: context.tint('detDescInk') ?? context.palette.ink, height: fine('detDescLine')).fineFont('detDesc'),
                ),
                      ],
                    'menu' => [if (item.menu != null) MenuCardView(item.menu!)],
                    'attributes' => [
                if (item.attributes.isNotEmpty) ...[
                  Text('المواصفات', style: TextStyle(fontSize: fine('detHead'), fontWeight: FontWeight.w700, color: context.tint('detHeadInk'))),
                  const SizedBox(height: 8),
                  ListingAttributesCard(item.attributes),
                ],
                      ],
                    'transport' => [
                // عند شراء عفش أو سيارة: عروض النقل تظهر مباشرة بأسعار السيرفر.
                if (!own &&
                    !item.isRental &&
                    widget.st.enableShipping &&
                    (item.categoryId == 'furniture' || item.categoryId == 'cars')) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      color: context.palette.primary.withValues(alpha: 0.05),
                      border: Border.all(color: context.palette.primary.withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.local_shipping_rounded, color: context.palette.primary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text('عروض النقل لهذا الإعلان',
                                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: context.palette.ink)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text('من موقع البائع إلى موقعك • يصل الطلب لأقرب سائق',
                            style: TextStyle(color: context.palette.muted, fontSize: 12.5)),
                        const SizedBox(height: 10),
                        TransportOffers(
                          st: widget.st,
                          pickup: item.location,
                          dropoff: widget.st.userLocation,
                          vehicles: item.categoryId == 'cars' ? const ['carCarrier'] : const ['pickup', 'dyna', 'lorry'],
                          onOrder: (v) => Navigator.push(
                            context,
                            stateRoute(widget.st, () => RideRequestPage(widget.st, listing: item, initialVehicle: v)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                      ],
                    'boards' => [for (final b in boardsIn(widget.st, 'listing')) AdBoardView(key: ValueKey(b.id), st: widget.st, board: b)],
                    'post' => [
                // مثل منشور فيسبوك: التفاعلات والتعليقات مباشرة تحت الإعلان.
                if (widget.st.liveMode && (widget.st.enableComments || widget.st.enableReactions)) ...[
                  PageLook(id: 'comments', child: ListingPostSection(key: ValueKey('post-${item.id}'), st: widget.st, item: item)),
                ],
                      ],
                    _ => const <Widget>[],
                  },
                ]),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: EdgeInsets.fromLTRB(fine('detBarPad'), 10, fine('detBarPad'), 12),
          decoration: BoxDecoration(
            color: context.tint('detBarBg') ?? context.palette.card,
            border: Border(top: BorderSide(color: context.palette.border)),
          ),
          child: _DetailBar(child: own
              ? Row(
                  children: [
                    Icon(Icons.storefront_rounded,
                        color: context.palette.primary),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('هذا إعلانك • تديره من النقاط الثلاث أعلى الصفحة'),
                    ),
                  ],
                )
              : Row(
                  children: [
                    for (final (i, part) in _actions(item).indexed) ...[
                      if (i > 0) const SizedBox(width: 8),
                      ...switch (part) {
                        'request' => [
                    Expanded(
                      child: item.isAuction
                          ? FilledButton.icon(
                              style: FilledButton.styleFrom(
                                  backgroundColor: context.palette.danger),
                              onPressed: () => Navigator.push(
                                context,
                                stateRoute(widget.st,
                                    () => AuctionDetailPage(widget.st, item)),
                              ),
                              icon: const Icon(Icons.gavel_rounded),
                              label: const Text('دخول المزاد'),
                            )
                          : widget.st.cart.allows(item)
                          ? ListenableBuilder(
                              listenable: widget.st.cart,
                              builder: (context, _) {
                                final inCart = widget.st.cart.qtyOf(item.id) > 0;
                                return Row(children: [
                                  Expanded(
                                    child: FilledButton.icon(
                                      onPressed: () => buyNow(context, widget.st, item),
                                      icon: const Icon(Icons.shopping_bag_outlined),
                                      label: const Text('شراء الآن', maxLines: 1, overflow: TextOverflow.ellipsis),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton.outlined(
                                    tooltip: inCart ? 'عرض السلة' : 'أضف إلى السلة',
                                    onPressed: () => inCart ? openCart(context, widget.st) : addToCart(context, widget.st, item),
                                    icon: Icon(inCart ? Icons.shopping_bag_rounded : Icons.add_shopping_cart_rounded),
                                  ),
                                ]);
                              },
                            )
                          : FilledButton.icon(
                              onPressed: () => showPurchaseRequestSheet(
                                  context, widget.st, item),
                              icon: const Icon(Icons.shopping_bag_outlined),
                              label: Text(
                                  item.isRental ? 'طلب حجز' : 'طلب شراء'),
                            ),
                    ),
                        ],
                        'chat' => [
                    IconButton.outlined(
                      tooltip: 'مراسلة البائع',
                      onPressed: () => openChatWithSeller(context, widget.st, item),
                      icon: const Icon(Icons.chat_rounded),
                    ),
                        ],
                        _ => [
                      IconButton.outlined(
                        tooltip: 'اطلب سيارة لنقلها',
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
                      },
                    ],
                  ],
                )),
        ),
      ),
    );
  }
}

/// ارتفاع أزرار صفحة الإعلان وحجم كتابتها من الاستوديو.
class _DetailBar extends StatelessWidget {
  final Widget child;
  const _DetailBar({required this.child});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final h = fine('detBarHeight'), size = fine('detBarText');
    final style = t.filledButtonTheme.style ?? const ButtonStyle();
    return Theme(
      data: t.copyWith(
        filledButtonTheme: FilledButtonThemeData(
          style: style.copyWith(
            minimumSize: h == 0 ? null : WidgetStatePropertyAll(Size(0, h)),
            textStyle: size == 0 ? null : WidgetStatePropertyAll((style.textStyle?.resolve(const {}) ?? t.textTheme.labelLarge ?? const TextStyle()).copyWith(fontSize: size)),
          ),
        ),
        iconButtonTheme: IconButtonThemeData(style: (t.iconButtonTheme.style ?? const ButtonStyle()).copyWith(minimumSize: h == 0 ? null : WidgetStatePropertyAll(Size(h, h)))),
      ),
      child: child,
    );
  }
}

/// أجزاء صفحة ترتّبها الإدارة بمسافة واحدة بينها، والجزء الفارغ لا يترك فراغاً.
List<Widget> _spaced(double gap, List<List<Widget>> parts) => [
      for (final (i, part) in parts.where((p) => p.isNotEmpty).indexed) ...[if (i > 0) SizedBox(height: gap), ...part],
    ];

/// مدد المزاد المتاحة بالساعات ضمن أقصى مدة حددتها الإدارة (`auction.maxHours`).
Map<int, String> auctionDurations([Map<int, String>? choices]) {
  const defaultMax = 336;
  final base = choices ??
      {
        for (final o in RemoteControl.current.activeOptions('auction.durations'))
          if (int.tryParse(o.id.replaceFirst('h', '')) case final int hours) hours: o.label,
      };
  final max = setting('auction.maxHours', defaultMax);
  final out = {for (final e in base.entries) if (e.key <= max) e.key: e.value};
  // مدة أقصى عدّلتها الإدارة وليست في القائمة تُضاف كخيار، وإلا بقي الإعداد بلا أثر.
  if (max != defaultMax && !out.containsKey(max)) {
    final days = max ~/ 24;
    out[max] = max % 24 != 0 ? '$max ساعة' : (days >= 3 && days <= 10 ? '$days أيام' : '$days يوم');
  }
  return out;
}

class AddListingPage extends StatefulWidget {
  final HarajState st;
  final VoidCallback onAdded;

  /// أقسام متجر الجهة (حساب الأعمال)؛ تظهر قائمة لاختيار القسم.
  final List<String> sections;

  /// إضافة صنف لمتجر حساب أعمال: مكوناته ومقبلاته، ولموظفه بلا مزاد ولا تمييز.
  final StoreData? store;
  /// القسم أو المزاد المختار من زر الإضافة.
  final ({String category, bool auction, int turn}) pick;
  const AddListingPage(this.st, {super.key, required this.onAdded, this.sections = const [], this.store, this.pick = (category: '', auction: false, turn: 0)});
  @override
  State<AddListingPage> createState() => _AddListingPageState();
}

class _AddListingPageState extends State<AddListingPage> {
  final titleCtrl = TextEditingController();
  final priceCtrl = TextEditingController();
  final descCtrl = TextEditingController();
  final mediaKey = GlobalKey<ListingMediaPickerState>();
  final _fieldsKey = GlobalKey<ListingFieldsFormState>();
  final _menuKey = GlobalKey<MenuEditorState>();
  final _offerKey = GlobalKey<StockSaleFieldsState>();
  final _costKey = GlobalKey<CostFieldsState>();
  StoreData? get _store => widget.store;
  List<String> get _sections => _store == null ? widget.sections : [for (final s in _store!.sections) s.name];
  bool get _staff => _store?.owner == false;
  /// موقع المتجر محفوظ، فلا يُسأل عنه مع كل صنف.
  bool get _placed => _store?.location != null;
  final incrementCtrl = TextEditingController(text: '50');
  final buyNowCtrl = TextEditingController();
  String _section = '';
  late String cat = _storeCat ??
      widget.st.categories
          .firstWhere((c) => c.id != 'auctions', orElse: () => widget.st.categories.first)
          .id;

  /// قسم آخر صنف في المتجر، وللمطعم الجديد أول أقسام السلة.
  String? get _storeCat {
    final store = widget.store;
    if (store == null) return null;
    if (store.items.isNotEmpty) return store.items.first.categoryId;
    return store.type == 'restaurant' ? widget.st.mains.where((m) => m.cart).firstOrNull?.items.firstOrNull : null;
  }
  String cond = 'مستعمل';
  String rentalPeriod = 'شهري';
  bool isAuction = false;
  bool isFeatured = false;
  int auctionHours = 24;
  final hoursCtrl = TextEditingController();
  final featureCtrl = TextEditingController();
  bool _hideBidders = setting('auction.hideBiddersDefault', false);
  int? get _featureDays => featureByDays ? FeatureDaysField.parse(featureCtrl.text) : null;
  bool _publishing = false;
  String _stage = '';
  // موقع الإعلان: المنطقة والمدينة والحي من قائمة دولة المستخدم.
  late String _region = widget.st.geo.containsKey(widget.st.region)
      ? widget.st.region
      : (widget.st.geo.keys.isEmpty ? '' : widget.st.geo.keys.first);
  String _city = '';
  String _district = '';

  void _applyPick() {
    final (:category, :auction, :turn) = widget.pick;
    if (turn == 0) return;
    if (category.isNotEmpty) cat = category;
    isAuction = auction;
  }

  @override
  void initState() {
    super.initState();
    _applyPick();
  }

  @override
  void didUpdateWidget(AddListingPage old) {
    super.didUpdateWidget(old);
    if (old.pick != widget.pick) _applyPick();
  }

  @override
  void dispose() {
    for (final c in [titleCtrl, priceCtrl, descCtrl, incrementCtrl, buyNowCtrl, hoursCtrl, featureCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  /// أقل طول للوصف: خيار القسم يحل محل الإعداد العام.
  int _descMin(PublishRules r) => switch (r.description) {
        'required' => max(1, setting('listings.descMin', 0)),
        '' => setting('listings.descMin', 0),
        _ => 0,
      };

  int get _cost =>
      _staff ? 0 : (_store != null ? _store!.itemCost : widget.st.listingsPaid ? widget.st.standardAdCostCoins : 0) + (isFeatured ? _featureCost : 0);
  int get _featureCost => featureByDays
      ? featureCost(_featureDays ?? 0, base: widget.st.featuredAdCostCoins, span: widget.st.featuredDurationDays)
      : widget.st.featuredAdCostCoins;

  Future<void> _publish() async {
    final st = widget.st;
    if (!await ensureSignedIn(context, st)) return;
    if (!mounted) return;
    // قسم بلا مزاد اختير بعد تشغيل المفتاح.
    if (!st.publishRules(cat).auction) isAuction = false;
    if (!st.publishRules(cat).feature) isFeatured = false;
    if (_store == null && st.control.isStore(cat)) return showAppSnack(context, 'هذا قسم متاجر. أضف أصنافك من «إدارة المتجر» في حساب الأعمال.', error: true);
    if (_store == null && !st.publishRules(cat).allowed) return showAppSnack(context, publishRefusal(st.publishRules(cat)), error: true);
    final title = titleCtrl.text.trim();
    final price = double.tryParse(
            normalizeDigits(priceCtrl.text).replaceAll(',', '').trim()) ??
        0;
    final increment = double.tryParse(normalizeDigits(incrementCtrl.text).trim()) ?? 0;
    final buyNow = double.tryParse(normalizeDigits(buyNowCtrl.text).replaceAll(',', '').trim());
    final (typedHours, hoursError) = AuctionHoursField.read(hoursCtrl);
    final problem = (isAuction ? hoursError : null) ?? (isFeatured && featureByDays ? featureDaysError(_featureDays) : null);
    if (problem != null) {
      showAppSnack(context, problem, error: true);
      return;
    }
    if (isAuction && buyNow != null && buyNow > 0 && buyNow <= price) {
      showAppSnack(context, 'سعر الإغلاق الفوري يجب أن يكون أعلى من سعر البداية', error: true);
      return;
    }
    final titleMin = setting('listings.titleMin', 3);
    if (title.length < titleMin) {
      showAppSnack(context, 'اكتب عنواناً واضحاً للإعلان ($titleMin أحرف على الأقل)', error: true);
      return;
    }
    final costProblem = _costKey.currentState?.validate();
    if (costProblem != null) return showAppSnack(context, costProblem, error: true);
    if (price <= 0 || price > 100000000) {
      showAppSnack(context, 'أدخل سعراً صحيحاً بالريال', error: true);
      return;
    }
    final fieldProblem = _fieldsKey.currentState?.validate();
    final descMin = _descMin(st.publishRules(cat));
    if (descCtrl.text.trim().length < descMin) {
      showAppSnack(context, descMin == 1 ? 'اكتب وصفاً للإعلان' : 'اكتب وصفاً للإعلان ($descMin حرفاً على الأقل)', error: true);
      return;
    }
    if (fieldProblem != null) {
      showAppSnack(context, fieldProblem, error: true);
      return;
    }
    final media = mediaKey.currentState;
    final mediaProblem = _offerKey.currentState?.validate(price) ?? _menuKey.currentState?.validate() ?? (st.liveMode ? media?.validate() : null);
    if (mediaProblem != null) {
      showAppSnack(context, mediaProblem, error: true);
      return;
    }
    if (isAuction && increment < 1) {
      showAppSnack(context, 'حدد أقل زيادة للمزايدة', error: true);
      return;
    }
    if (!_placed && st.geo.isNotEmpty && (_region.isEmpty || _city.isEmpty)) {
      showAppSnack(context, 'اختر المنطقة والمدينة للإعلان', error: true);
      return;
    }
    if (st.goldCoins < _cost) {
      showAppSnack(context, 'رصيدك ${st.goldCoins} عملة ويحتاج النشر $_cost عملة. اشحن رصيدك من «حسابي».',
          error: true);
      return;
    }
    setState(() {
      _publishing = true;
      _stage = 'جاري تحديد الموقع...';
    });
    try {
      final location = _placed ? _store!.location : await requireLocation(
        context,
        st,
        reason: 'موقع الإعلان إجباري حتى يرى المشترون المسافة ويطلبوا الشحن بدقة.',
      );
      if (!mounted) return;
      if (location == null) {
        showAppSnack(context, 'لا يمكن نشر الإعلان بدون تحديد الموقع', error: true);
        return;
      }
      setState(() => _stage = 'جاري النشر...');
      await st.publishListing(
        title: title,
        categoryId: cat,
        priceSar: price,
        condition: cond,
        location: location,
        description: descCtrl.text.trim(),
        images: media?.photoUrls ?? const [],
        videoUrl: media?.videoUrl ?? '',
        isAuction: isAuction,
        isFeatured: isFeatured,
        rentalPeriod: widget.st.isRentalCategory(cat) && !isAuction ? rentalPeriod : '',
        auctionHours: typedHours ?? auctionHours,
        hideBidders: sellerControlsBidders ? _hideBidders : null,
        featuredDays: _featureDays,
        minIncrement: increment,
        buyNowPrice: isAuction ? buyNow : null,
        section: _section,
        region: _placed ? '' : _region,
        gov: _placed ? '' : _city,
        district: _placed ? '' : _district,
        store: _store,
        menu: _menuKey.currentState?.value,
        offer: {...?_offerKey.currentState?.changes, ...?_costKey.currentState?.changes},
        attributes: _fieldsKey.currentState?.values ?? const {},
      );
      if (!mounted) return;
      for (final c in [titleCtrl, priceCtrl, descCtrl, buyNowCtrl]) {
        c.clear();
      }
      media?.clear();
      _fieldsKey.currentState?.clear();
      _menuKey.currentState?.clear();
      _offerKey.currentState?.clear();
      _costKey.currentState?.clear();
      setState(() {
        isAuction = false;
        isFeatured = false;
      });
      AppSounds.play('listingPublished');
      showAppSnack(context, _store == null ? 'تم نشر إعلانك بنجاح' : 'أُضيف الصنف إلى المتجر');
      widget.onAdded();
    } catch (e) {
      if (mounted) showAppSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final cats = st.shownCategories.where((c) => c.id != 'auctions' && (_store != null || (st.publishRules(c.id).allowed && !st.control.isStore(c.id)))).toList();
    if (!cats.any((c) => c.id == cat) && cats.isNotEmpty) cat = cats.first.id;
    final durations = auctionDurations();
    // عطّلت الإدارة الخيار المحدد أثناء الكتابة: ننتقل لأول خيار متاح.
    final conditions = st.control.activeOptions('listing.conditions');
    if (!conditions.any((o) => o.id == cond)) cond = conditions.first.id;
    final periods = st.control.activeOptions('listing.rentalPeriods');
    if (!periods.any((o) => o.id == rentalPeriod)) rentalPeriod = periods.first.id;
    final fields = [for (final f in st.control.listingFields) if (f.showsIn(cat)) f];
    if (!durations.containsKey(auctionHours)) auctionHours = durations.keys.last;
    final rules = st.publishRules(cat);
    if (!rules.auction) isAuction = false;
    if (!rules.feature) isFeatured = false;
    final parts = [
      for (final x in rules.order(st.control.visibleIds('add.fields')))
        if (!(_staff && (x == 'auction' || x == 'feature')) && !(_placed && x == 'geo')) ...[
          if (x == 'media' && _store != null) 'menu',
          x,
        ],
    ];
    // الوصف الإلزامي يظهر ولو أُخفيت خانته، وإلا تعذر النشر.
    if (_descMin(rules) > 0 && !parts.contains('description')) parts.insert(parts.indexOf('media'), 'description');
    return Scaffold(
      appBar: AppBar(title: Text(_store != null ? 'إضافة صنف للمتجر' : widget.sections.isNotEmpty ? 'إضافة منتج لمتجرك' : rules.formTitle.isEmpty ? 'إضافة إعلان جديد' : rules.formTitle)),
      // كل الخانات مبنية دائماً (لا ListView): ما كُتب أو رُفع يبقى مهما كان ترتيبها.
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ..._spaced(12, [
            for (final part in parts)
            switch (part) {
          'title' => [
          TextField(
            controller: titleCtrl,
            maxLength: setting('listings.titleMax', 100),
            decoration: InputDecoration(labelText: _store != null ? 'اسم الصنف' : rules.nameLabel.isEmpty ? 'عنوان الإعلان' : rules.nameLabel),
          ),
          ],
          'category' => [
          if (_sections.isNotEmpty) ...[
            DropdownButtonFormField<String>(
              initialValue: _sections.contains(_section) ? _section : null,
              decoration: const InputDecoration(labelText: 'قسم المتجر', prefixIcon: Icon(Icons.storefront_rounded)),
              items: [for (final x in _sections) DropdownMenuItem(value: x, child: RawText(x))],
              onChanged: (v) => setState(() => _section = v ?? ''),
            ),
            const SizedBox(height: 12),
          ],
          DropdownButtonFormField<String>(
            key: ValueKey('cat-$cat'),
            initialValue: cats.any((c) => c.id == cat) ? cat : null,
            decoration: const InputDecoration(labelText: 'القسم'),
            items: cats
                .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                .toList(),
            onChanged: (v) => setState(() => cat = v ?? cat),
          ),
          ],
          'price' => [
          if (_store?.costsOn == true && !isAuction) CostFields(key: _costKey, price: priceCtrl),
          TextField(
            controller: priceCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
                labelText: isAuction ? 'سعر بداية المزاد (ر.س)' : _store?.costsOn == true ? 'سعر البيع (ر.س)' : rules.priceLabel.isEmpty ? 'السعر (ر.س)' : rules.priceLabel),
          ),
          ],
          'condition' => [
          DropdownButtonFormField<String>(
            key: ValueKey('cond-$cond'),
            initialValue: cond,
            decoration: const InputDecoration(labelText: 'الحالة'),
            items: [for (final o in conditions) DropdownMenuItem(value: o.id, child: Text(o.label))],
            onChanged: (v) => setState(() => cond = v ?? cond),
          ),
          ],
          'custom' => [
          if (fields.isNotEmpty) ListingFieldsForm(key: _fieldsKey, fields: fields),
          ],
          'geo' => [
          if (st.geo.isNotEmpty) ...[
            _ListingGeoPicker(
              st: st,
              region: _region,
              city: _city,
              district: _district,
              onChanged: (r, c, d) => setState(() {
                _region = r;
                _city = c;
                _district = d;
              }),
            ),
          ],
          ],
          'description' => [
          TextField(
            controller: descCtrl,
            minLines: 3,
            maxLines: 6,
            maxLength: setting('listings.descMax', 2000),
            decoration: InputDecoration(
              labelText: rules.descLabel.isEmpty ? 'الوصف' : rules.descLabel,
              hintText: rules.descHint.isEmpty ? 'المواصفات، سبب البيع، العيوب إن وجدت...' : rules.descHint,
            ),
          ),
          ],
          'media' => [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: ListingMediaPicker(
                key: mediaKey,
                st: st,
                minPhotos: _store?.limit('photos', 1) ?? min(rules.minPhotos ?? st.minPhotos, st.maxPhotos),
                videoMode: _store != null ? (st.videoMode == 'off' ? 'off' : 'optional') : rules.video.isEmpty ? null : rules.video,
              ),
            ),
          ),
          ],
          'menu' => [
            StockSaleFields(key: _offerKey),
            MenuEditor(key: _menuKey, maxGroups: _store?.limit('groups', 8) ?? 8, maxOptions: _store?.limit('options', 20) ?? 20),
          ],
          'rental' => [
          if (st.isRentalCategory(cat) && !isAuction) ...[
            DropdownButtonFormField<String>(
              key: ValueKey('period-$rentalPeriod'),
              initialValue: rentalPeriod,
              decoration: const InputDecoration(labelText: 'مدة الإيجار'),
              items: [for (final o in periods) DropdownMenuItem(value: o.id, child: Text(o.label))],
              onChanged: (v) => setState(() => rentalPeriod = v ?? rentalPeriod),
            ),
          ],
          ],
          'auction' => [
          if (st.enableAuctions)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('عرض في المزاد'),
              value: isAuction,
              onChanged: (v) => setState(() => isAuction = v),
            ),
          if (isAuction) ...[
            DropdownButtonFormField<int>(
              key: ValueKey('auction-$auctionHours'),
              initialValue: auctionHours,
              decoration: const InputDecoration(labelText: 'مدة المزاد'),
              items: durations.entries
                  .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                  .toList(),
              onChanged: (v) => setState(() => auctionHours = v ?? auctionHours),
            ),
            if (setting('auction.freeHours', false)) ...[const SizedBox(height: 12), AuctionHoursField(hoursCtrl)],
            const SizedBox(height: 12),
            TextField(
              controller: incrementCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'أقل زيادة لكل مزايدة (ر.س)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: buyNowCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'سعر الإغلاق الفوري (اختياري)',
                helperText: 'أول من يصل لهذا السعر يفوز فوراً، ويصلك اسمه ورقمه',
                prefixIcon: Icon(Icons.flash_on_rounded),
              ),
            ),
            if (sellerControlsBidders) HideBiddersSwitch(value: _hideBidders, onChanged: (v) => setState(() => _hideBidders = v)),
          ],
          ],
          'feature' => [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: featureByDays
                ? const Text('تمييز الإعلان')
                : Text('تمييز الإعلان (+${st.featuredAdCostCoins} عملة • ${st.featuredDurationDays} أيام)'),
            subtitle: Text('الإعلان يبقى ${st.adDurationDays} يوماً'),
            value: isFeatured,
            onChanged: (v) => setState(() {
              isFeatured = v;
              if (featureCtrl.text.isEmpty) featureCtrl.text = '${st.featuredDurationDays}';
            }),
          ),
          if (isFeatured && featureByDays) FeatureDaysField(controller: featureCtrl, onChanged: (_) => setState(() {})),
          ],
          _ => const <Widget>[],
            },
          ]),
          const SizedBox(height: 8),
          if (_staff) Text('سعر النشر على رصيد المتجر', textAlign: TextAlign.center, style: TextStyle(color: context.palette.muted)) else Text(
            'تكلفة النشر: $_cost عملة • رصيدك ${st.goldCoins} عملة',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: st.goldCoins < _cost ? context.palette.danger : context.palette.muted),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _publishing ? null : _publish,
            icon: const Icon(Icons.publish_rounded),
            label: Text(_publishing ? _stage : _store != null ? 'إضافة الصنف' : rules.submit.isEmpty ? 'نشر الإعلان الآن' : rules.submit),
          ),
        ]),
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

  Future<void> _startPayPalOrder(int coins, {bool custom = false}) async {
    try {
      // العنوان في صفحة الدفع يُعبأ من الموقع؛ ومن لا يسمح به يكمل الدفع ويكتبه بنفسه.
      final locate = st.paypalPrefill && await PermissionsFlow.rationale(context, st, 'location');
      if (!mounted) return;
      final res = await st.createPayPalOrder(coins, custom: custom, locate: locate);
      final uri = Uri.parse(res['approveUrl'].toString());
      // صفحة PayPal تُفتح داخل التطبيق على إدخال البطاقة، وبعد الدفع يرجع المستخدم تلقائياً.
      var launched = false;
      try {
        launched = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
      } catch (_) {
        launched = false;
      }
      if (!launched) launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!mounted) return;
      if (!launched) {
        st.clearPendingOrder();
        showAppSnack(context, 'تعذر فتح صفحة PayPal. تأكد من وجود متصفح على الجهاز.',
            error: true);
        return;
      }
    } catch (e) {
      if (!mounted) return;
      showAppSnack(context, friendlyError(e), error: true);
    }
  }

  Future<void> _confirmPayPalOrder() => st.checkPendingPayment(tryCapture: true);

  Future<void> _cancelPending() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء طلب الدفع'),
        content: const Text(
            'إذا كنت قد دفعت فعلاً فستُضاف العملات تلقائياً خلال لحظات، فلا تلغِ الطلب. هل تريد إلغاء طلب الدفع؟'),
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
    if (!st.paypalOn) {
      text = 'الشحن عبر PayPal متوقف مؤقتاً من الإدارة.';
    } else if (st.paypalBackendUrl.isEmpty) {
      text = 'الشحن غير متاح حالياً. حاول لاحقاً.';
    } else if (st.backendStatus == BackendStatus.offline) {
      text = 'تعذر الاتصال. تحقق من الإنترنت وحاول مجدداً.';
      color = p.danger;
      icon = Icons.wifi_off_rounded;
    } else if (st.backendStatus == BackendStatus.degraded) {
      // تفاصيل إعداد PayPal تظهر للمشرفين في تطبيق الإدارة فقط.
      text = 'الشحن الإلكتروني غير متاح حالياً. حاول لاحقاً.';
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
    final canPay = st.paypalOn && st.paypalBackendUrl.isNotEmpty && !busy;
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
                      SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: p.gold)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'بانتظار إتمام الدفع (${st.pendingOrderCoins ?? '—'} عملة)',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('أكمل الدفع في صفحة PayPal، وستُضاف العملات تلقائياً فور نجاح العملية.',
                      style: TextStyle(color: p.ink, fontSize: 12.5, height: 1.4)),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: busy ? null : _confirmPayPalOrder,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('تحقق الآن'),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: busy ? null : _cancelPending,
                        child: const Text('إلغاء الطلب'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (st.packages.isEmpty)
          const Card(
            child: ListTile(
              leading: AppIcon(Icons.inventory_2_outlined),
              title: Text('لا توجد باقات متاحة حالياً'),
            ),
          ),
        ...st.packages.map(
          (pkg) => Card(
            child: ListTile(
              leading: _CoinStack(count: (st.packages.indexOf(pkg) + 1).clamp(1, 4)),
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
                            fontSize: 11,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ],
              ),
              subtitle: Text(
                  '${formatSar(pkg.priceSar)} • الدفع عبر PayPal'),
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
        if (st.customCoinsEnabled) _CustomCoinsCard(st: st, enabled: canPay, onBuy: (c) => _startPayPalOrder(c, custom: true)),
        // البطاقة تُحفظ في حساب PayPal نفسه (لا نحفظ أرقام البطاقات في التطبيق إطلاقاً).
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: p.paypalBlue.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.paypalBlue.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              Icon(Icons.credit_card_rounded, color: p.paypalBlue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'احفظ بطاقتك مرة واحدة في حساب PayPal (مع «البقاء متصلاً»)، فلا تحتاج لإدخالها مع كل شحن. '
                  'لأمانك لا يحفظ التطبيق أرقام البطاقات أبداً.',
                  style: TextStyle(fontSize: 12.5, color: p.ink, height: 1.5),
                ),
              ),
            ],
          ),
        ),
        if (st.lastSyncAt != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'الأسعار محدّثة',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.muted, fontSize: 12),
            ),
          ),
      ],
    );
  }
}




/// زر مربع بجوار خانة البحث، ويأخذ بروز الأزرار من الاستوديو.
class _HeaderButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  const _HeaderButton({required this.label, required this.icon, required this.onTap});

  @override
  State<_HeaderButton> createState() => _HeaderButtonState();
}

class _HeaderButtonState extends State<_HeaderButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final slim = fineText('homeBoxStyle') == 'slim';
    final r = fine('homeBtnRadius');
    final radius = BorderRadius.circular(r);
    return Tooltip(
      message: widget.label,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: BoxDecoration(
            color: fineColor('homeBtnColor') ?? (slim ? p.card : Colors.white.withValues(alpha: 0.2)),
            borderRadius: radius,
            border: Border.all(color: slim ? fieldLine(context) : Colors.white.withValues(alpha: 0.3), width: slim ? 1.2 : 1),
          ),
          child: InkWell(
            onTap: widget.onTap,
            onHighlightChanged: (v) => setState(() => _down = v),
            borderRadius: radius,
            child: FxBox(
              pressed: _down,
              enabled: fineOn('btnHeader'),
              radius: r,
              haptic: fineOn('btnHaptic'),
              child: Padding(
                padding: EdgeInsets.all(fine('homeBtnPad')),
                child: Icon(widget.icon, size: fine('homeBtnIcon'), color: fineColor('homeBtnIconColor') ?? (slim ? headTone(context) : Colors.white)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeTopPill extends StatelessWidget {
  final HarajState st;
  final VoidCallback? onOpenProfile;
  const _HomeTopPill({required this.st, this.onOpenProfile});

  /// مقياس المحتوى: 1، أو ما يملأ ارتفاع الشريط إن اختارت الإدارة تكيّف المحتوى معه.
  static double _scale(BuildContext context, HarajState st) =>
      fineText('pillFit') == 'fit' ? ((st.topBarHeight - 8) / _tall(context, 1)).clamp(0.6, 2.0) : 1;

  /// حجم الكتابة بعد التكيف: لا يصغر عن المقروء إلا إن اختارت الإدارة أصغر منه.
  static double _size(String key, double k) => max(min(11, fine(key)), fine(key) * _soft(k));

  /// الكتابة والأدوات تكبر أقل من الصورة، فيبقى للاسم مكانه بينها.
  static double _soft(double k) => min(k, 1.2);

  /// تتسع لكل ما في الشريط مهما كبّرته الإدارة.
  static double _tall(BuildContext context, double k) {
    final text = MediaQuery.textScalerOf(context).scale(1);
    final lines = (fineOn('pillHelloShow') ? _size('pillHello', k) * 1.3 : 0) + (fineOn('pillNameShow') ? _size('pillName', k) * 1.35 * (fineText('pillNameFit') == 'wrap' ? 2 : 1) : 0);
    final bell = fine('pillBell') * _soft(k) + (fineText('pillBellBox') == 'none' ? 0 : fine('pillBellPad') * 2 + 4);
    final coins = max(fineOn('pillCoinShow') ? fine('pillCoin') * _soft(k) : 0.0, _size('pillCoins', k) * 1.35 * text) + fine('pillCoinsPadY') * 2 + fine('pillCoinsDepth');
    return [
      if (fineOn('pillAvatarShow')) fine('pillAvatar') * 2 * k + 8,
      text * lines + 8,
      if (fineOn('pillBellShow')) bell + 8,
      if (fineOn('pillCoinsShow')) coins + 8,
    ].fold(36.0, max);
  }

  static double _height(BuildContext context, HarajState st) => _tall(context, _scale(context, st));

  static double barHeight(BuildContext context, HarajState st) => max(st.topBarHeight, _height(context, st) + 8) + topBarDrop;

  Widget _greeting(Color ink, bool light, Color goldLight, double k) {
    final style = TextStyle(
      color: fineColor('pillHelloColor') ?? (light || goldLight.computeLuminance() < 0.35 ? ink.withValues(alpha: 0.8) : goldLight),
      fontSize: _size('pillHello', k),
      fontWeight: FontWeight.w700,
      height: 1.25,
    ).fineFont('pillHello');
    if (fineText('pillHelloMode') == 'fixed') return Text('أهلاً بك', maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    final hour = DateTime.now().hour;
    return hour >= 4 && hour < 12
        ? Text('صباح الخير', maxLines: 1, overflow: TextOverflow.ellipsis, style: style)
        : Text('مساء الخير', maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final k = _scale(context, st);
    final skin = topBarSkin(context);
    final ink = skin.ink ?? Colors.white;
    final light = skin.light;
    final layout = fineText('pillLayout'), fit = fineText('pillNameFit');
    final centered = layout == 'center';
    final ring = fine('pillAvatarRing'), glow = fine('pillAvatarGlow'), r = fine('pillAvatar') * k, round = fine('pillAvatarRound');
    final ringInk = fineColor('pillAvatarRingInk');

    final avatar = InkWell(
      onTap: onOpenProfile,
      customBorder: round >= 1 ? const CircleBorder() : RoundedRectangleBorder(borderRadius: BorderRadius.circular(r * round)),
      child: Container(
        padding: EdgeInsets.all(ring),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular((r + 4) * round),
          color: ring > 0 ? ringInk ?? CoinsPill.gold : null,
          boxShadow: [if (glow > 0) BoxShadow(color: (ringInk ?? p.gold).withValues(alpha: 0.6), blurRadius: glow)],
        ),
        child: TierAvatar(
          source: st.avatarSource,
          name: st.userName,
          radius: r - ring,
          tier: st.myTier,
          staff: st.myStaff,
          verified: st.kycStatus == KycStatus.verified && fineOn('pillAvatarBadge'),
          round: round,
          fit: fineText('pillAvatarFill') == 'contain' ? BoxFit.contain : BoxFit.cover,
        ),
      ),
    );

    final full = st.isGuest ? 'زائر' : st.userName;
    final shown = fineText('pillNameMode') == 'first' ? full.trim().split(RegExp(r'\s+')).first : full;
    final nameStyle = TextStyle(color: fineColor('pillNameColor') ?? ink, fontWeight: FontWeight.w900, fontSize: _size('pillName', k), height: 1.3).fineFont('pillName');
    Widget label(TextStyle style) => RawText(shown, maxLines: fit == 'wrap' ? 2 : 1, overflow: TextOverflow.ellipsis, textAlign: centered ? TextAlign.center : null, style: style);
    // يصغر الخط حتى يظهر الاسم كاملاً، ولا ينزل عن المقروء: بعده يُختصر.
    final name = fit != 'shrink'
        ? label(nameStyle)
        : LayoutBuilder(builder: (context, box) {
            final painter = TextPainter(
              text: TextSpan(text: shown, style: DefaultTextStyle.of(context).style.merge(nameStyle)),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
              maxLines: 1,
            )..layout();
            final width = painter.width + 1;
            painter.dispose();
            final size = nameStyle.fontSize!;
            return label(nameStyle.copyWith(fontSize: (size * box.maxWidth / width).clamp(min(11.0, size), size)));
          });
    final hello = [if (fineOn('pillHelloShow')) _greeting(ink, light, p.goldLight, k)];
    final below = fineText('pillHelloPlace') == 'bottom';
    final names = Expanded(
      child: InkWell(
        onTap: onOpenProfile,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
          children: [
            if (!below) ...hello,
            Row(
              mainAxisSize: centered ? MainAxisSize.min : MainAxisSize.max,
              children: [
                if (fineOn('pillNameShow')) Flexible(child: name),
                // علم الدولة صغير جداً بجوار الاسم.
                if (fineOn('pillFlagShow') && !CountrySwitch.shown(st)) ...[const SizedBox(width: 4), CountryFlag(st.country, size: fine('pillFlag') * _soft(k))],
              ],
            ),
            if (below) ...hello,
          ],
        ),
      ),
    );

    final bell = [if (fineOn('pillBellShow')) NotificationBell(st, top: true, color: fineColor('pillBellColor') ?? (light ? ink : const Color(0xFFF5B942)), size: fine('pillBell') * _soft(k))];
    final coins = [
      if (fineOn('pillCoinsShow'))
        CoinsPill(st: st, top: true, textSize: _size('pillCoins', k), coinSize: fine('pillCoin') * _soft(k), onTap: () => openCoinStore(context, st)),
    ];
    final first = layout == 'swap' ? coins : bell, last = layout == 'swap' ? bell : coins;
    final tools = Row(mainAxisSize: MainAxisSize.min, children: [
      if (CountrySwitch.shown(st)) ...[CountrySwitch(st: st, ink: ink), SizedBox(width: fine('pillGapEnd'))],
      ...first,
      if (first.isNotEmpty && last.isNotEmpty) SizedBox(width: fine('pillGapEnd')),
      ...last,
    ]);
    final gap = SizedBox(width: fine('pillGap'));
    final content = Padding(
      padding: const EdgeInsetsDirectional.only(start: 4, end: 6),
      child: LayoutBuilder(builder: (context, box) {
        // على الشاشة الضيقة تصغر الأدوات معاً ويبقى للاسم مكانه.
        final end = ConstrainedBox(constraints: BoxConstraints(maxWidth: box.maxWidth * 0.48), child: FittedBox(fit: BoxFit.scaleDown, child: tools));
        final face = [if (fineOn('pillAvatarShow')) avatar];
        return Row(children: layout == 'mirror' ? [end, gap, names, gap, ...face] : [...face, if (face.isNotEmpty) gap, names, end]);
      }),
    );
    // الشريط الكامل يُرسم خلف الساعة أيضاً (TopBarBody في رأس الرئيسية).
    return SizedBox(
      height: _height(context, st),
      child: topBarFull ? content : TopBarBody(child: content),
    );
  }
}


/// كومة عملات ذهبية صغيرة (عددها يكبر مع حجم الباقة).
class _CoinStack extends StatelessWidget {
  final int count;
  const _CoinStack({required this.count});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 46,
      height: 46,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = 0; i < count; i++)
            Positioned(
              left: 4 + i * 5.0,
              top: 12 - i * 4.0,
              child: const GoldCoin3D(size: 28),
            ),
        ],
      ),
    );
  }
}

/// شحن عدد عملات يكتبه المستخدم بسعر موحد تحدده الإدارة.
class _CustomCoinsCard extends StatefulWidget {
  final HarajState st;
  final bool enabled;
  final ValueChanged<int> onBuy;
  const _CustomCoinsCard({required this.st, required this.enabled, required this.onBuy});

  @override
  State<_CustomCoinsCard> createState() => _CustomCoinsCardState();
}

class _CustomCoinsCardState extends State<_CustomCoinsCard> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  int get _coins => int.tryParse(normalizeDigits(_ctrl.text).trim()) ?? 0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final st = widget.st;
    final coins = _coins;
    final valid = coins >= st.customMinCoins && coins <= st.customMaxCoins;
    final sar = st.customCoinsSar(coins);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const GoldCoin3D(size: 26),
                const SizedBox(width: 8),
                Text('اكتب العدد الذي تريده', style: TextStyle(fontWeight: FontWeight.w900, color: p.ink)),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _ctrl,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'عدد العملات',
                hintText: 'من ${st.customMinCoins} إلى ${st.customMaxCoins}',
                suffixIcon: const Padding(padding: EdgeInsets.all(10), child: GoldCoin3D(size: 20)),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              coins == 0
                  ? 'سعر العملة الواحدة ${st.coinPriceSar.toStringAsFixed(2)} ر.س • من ${st.customMinCoins} إلى ${st.customMaxCoins} عملة'
                  : valid
                      ? 'الإجمالي ${formatSar(sar)}'
                      : 'العدد يجب أن يكون بين ${st.customMinCoins} و ${st.customMaxCoins}',
              style: TextStyle(color: valid || coins == 0 ? p.muted : p.danger, fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: p.paypalBlue),
              onPressed: widget.enabled && valid ? () => widget.onBuy(coins) : null,
              icon: const Icon(Icons.shopping_cart_checkout_rounded),
              label: Text(valid ? 'شحن $coins عملة' : 'شحن'),
            ),
          ],
        ),
      ),
    );
  }
}


/// اختيار المنطقة والمدينة والحي للإعلان (قائمة دولة المستخدم من الإدارة)،
/// مع إمكانية كتابة حي غير موجود في القائمة.
class _ListingGeoPicker extends StatelessWidget {
  final HarajState st;
  final String region;
  final String city;
  final String district;
  final void Function(String region, String city, String district) onChanged;
  const _ListingGeoPicker({
    required this.st,
    required this.region,
    required this.city,
    required this.district,
    required this.onChanged,
  });

  static const _other = '__other__';

  Future<void> _typeDistrict(BuildContext context) async {
    final c = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('اسم الحي'),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(hintText: 'مثال: حي الروضة')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('حفظ')),
        ],
      ),
    );
    if (v != null && v.isNotEmpty) onChanged(region, city, v.startsWith('حي ') ? v : 'حي $v');
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final regions = st.geo.keys.toList();
    final r = regions.contains(region) ? region : (regions.isEmpty ? '' : regions.first);
    final cities = st.geo[r]?.keys.toList() ?? const <String>[];
    final c = cities.contains(city) ? city : '';
    final dists = c.isEmpty ? const <String>[] : (st.geo[r]?[c] ?? const <String>[]);
    final d = district;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.place_rounded, color: p.primary, size: 20),
                const SizedBox(width: 6),
                Text('موقع الإعلان ${st.country.flag}', style: TextStyle(fontWeight: FontWeight.w800, color: p.ink)),
              ],
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: ValueKey('ar-$r'),
              initialValue: r.isEmpty ? null : r,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'المنطقة', isDense: true),
              items: [for (final x in regions) DropdownMenuItem(value: x, child: Text(x))],
              onChanged: (v) => onChanged(v ?? r, '', ''),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: ValueKey('ac-$r-$c'),
              initialValue: c.isEmpty ? null : c,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'المدينة', isDense: true),
              items: [for (final x in cities) DropdownMenuItem(value: x, child: Text(x))],
              onChanged: (v) => onChanged(r, v ?? '', ''),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              key: ValueKey('ad-$r-$c-$d'),
              initialValue: d.isEmpty ? null : (dists.contains(d) ? d : _other),
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'الحي',
                isDense: true,
                helperText: d.isNotEmpty && !dists.contains(d) ? d : null,
              ),
              items: [
                for (final x in dists) DropdownMenuItem(value: x, child: Text(x)),
                const DropdownMenuItem(value: _other, child: Text('حي آخر (اكتبه)')),
              ],
              onChanged: c.isEmpty
                  ? null
                  : (v) {
                      if (v == _other) {
                        _typeDistrict(context);
                      } else {
                        onChanged(r, c, v ?? '');
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }
}


/// تحديث إلزامي: النسخة المثبتة أقدم من أقل نسخة تسمح بها الإدارة.
class ForcedUpdatePage extends StatelessWidget {
  final HarajState st;
  const ForcedUpdatePage({super.key, required this.st});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      body: AppBackground(
        st: st,
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppLogo(st: st, size: 72, framed: true),
                  const SizedBox(height: 18),
                  Text('يلزم تحديث التطبيق',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: p.ink)),
                  const SizedBox(height: 8),
                  Text(
                    st.updateMessage.isNotEmpty
                        ? st.updateMessage
                        : 'هذه النسخة لم تعد مدعومة. حمّل النسخة الجديدة ثم ثبّتها فوق الحالية دون حذفها.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.muted, height: 1.5),
                  ),
                  const SizedBox(height: 6),
                  Text('نسختك: $appBuild • المطلوبة: ${st.minBuild} أو أحدث',
                      style: TextStyle(color: p.muted, fontSize: 12)),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () => openUpdateDownload(context, st),
                    icon: const Icon(Icons.download_rounded),
                    label: const Text('تحميل التحديث'),
                  ),
                  TextButton(onPressed: st.refreshBackend, child: const Text('تحققت، أعد المحاولة')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
