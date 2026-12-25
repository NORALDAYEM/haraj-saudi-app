import '../main.dart' show NetworkPhoto;
import 'ui_text.dart';

/// أيقونات التطبيق صور محفوظة داخله: الصورة التي تختارها الإدارة من المخزن (الاستوديو ← أيقونات التطبيق)،
/// وإلا المجسّمة الملوّنة إن فُعّلت، وإلا صورة الشكل المعتاد بلون الثيم. ما لا صورة له يبقى رمزاً.
class AppIcon extends StatelessWidget {
  final IconData icon;
  final double size;
  final Color? color;
  /// معرّف الأيقونة إن اختلف عن المعتاد لهذا الرمز (مثل أيقونات الشريط السفلي).
  final String? slot;

  /// الصورة المجسّمة الملوّنة دائماً (إن لم تستبدلها الإدارة)، مهما كانت المجموعة المختارة.
  final bool solid;
  const AppIcon(this.icon, {super.key, this.size = 24, this.color, this.slot, this.solid = false});

  /// ما اختارته الإدارة: المعرّف ← رابط الصورة في المخزن.
  static Map<String, String> custom = const {};

  /// المجموعة المجسّمة الملوّنة بدل الشكل المعتاد.
  static bool _colorful = false;
  static set colorful(bool v) => _colorful = v;

  /// مجموعة الثيم الحالي (`classic` أو `color`)، وتسبق اختيار الإدارة العام.
  static String? themed;
  static bool get colorful => themed == null ? _colorful : themed == 'color';

  static Iterable<IconData> get known => _keys.keys;

  /// هل تظهر للرمز صورة بألوانها (تحتاج أرضية فاتحة ومقاساً أكبر) بدل الشكل المعتاد بلون الثيم؟
  static bool has(IconData icon, [String? slot]) {
    final key = slot ?? _keys[icon];
    return key != null && (colorful || custom.containsKey(key));
  }

  /// صورة الشكل المعتاد للرمز.
  static String classicAsset(IconData icon) => 'backend/app_icons/classic/${icon.codePoint.toRadixString(16)}.webp';

  @override
  Widget build(BuildContext context) {
    // [Icon] يطبّق حجم الشاشة بنفسه.
    final symbol = Icon(icon, size: this.size, color: color);
    final size = this.size * PageLook.iconScale(context);
    final key = slot ?? _keys[icon];
    if (key == null) return symbol;
    final url = custom[key];
    if (url != null) return NetworkPhoto(url: url, width: size, height: size, fit: BoxFit.contain);
    final colorful = solid || AppIcon.colorful;
    return Image.asset(
      colorful ? 'backend/app_icons/$key.webp' : classicAsset(icon),
      width: size,
      height: size,
      color: colorful ? null : color ?? IconTheme.of(context).color,
      matchTextDirection: !colorful && icon.matchTextDirection,
      cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).ceil().clamp(16, 256),
      excludeFromSemantics: true,
      errorBuilder: (_, __, ___) => symbol,
    );
  }

  static final Map<IconData, String> _keys = {
    Icons.home_rounded: 'nav_home',
    Icons.home_outlined: 'nav_home',
    Icons.gavel_outlined: 'nav_auctions',
    Icons.add_circle_rounded: 'nav_add',
    Icons.chat_bubble_rounded: 'nav_chats',
    Icons.chat_bubble_outline_rounded: 'nav_chats',
    Icons.forum_rounded: 'nav_chats',
    Icons.chat_rounded: 'nav_chats',
    Icons.person_rounded: 'nav_profile',
    Icons.person_outline_rounded: 'nav_profile',
    Icons.apps_rounded: 'all',
    Icons.chair_rounded: 'chair',
    Icons.apartment_rounded: 'apartment',
    Icons.directions_car_rounded: 'car',
    Icons.smartphone_rounded: 'phone',
    Icons.gavel_rounded: 'gavel',
    Icons.label_rounded: 'label',
    Icons.home_work_rounded: 'home',
    Icons.pets_rounded: 'pets',
    Icons.sports_soccer_rounded: 'sports',
    Icons.computer_rounded: 'computer',
    Icons.handyman_rounded: 'tools',
    Icons.checkroom_rounded: 'fashion',
    Icons.child_friendly_rounded: 'baby',
    Icons.sports_esports_rounded: 'game',
    Icons.photo_camera_rounded: 'camera',
    Icons.card_giftcard_rounded: 'gift',
    Icons.restaurant_rounded: 'food',
    Icons.kebab_dining_rounded: 'shawarma',
    Icons.local_pizza_rounded: 'pizza',
    Icons.bakery_dining_rounded: 'pastry',
    Icons.cake_rounded: 'dessert',
    Icons.local_drink_rounded: 'juice',
    Icons.local_taxi_rounded: 'rides',
    Icons.work_rounded: 'jobs',
    Icons.inventory_2_rounded: 'parcel',
    Icons.local_shipping_rounded: 'truck',
    Icons.handshake_rounded: 'partners',
    Icons.hotel_rounded: 'hotel',
    Icons.store_rounded: 'store',
    Icons.business_center_rounded: 'business',
    Icons.meeting_room_rounded: 'apartment_owner',
    Icons.storefront_rounded: 'listings',
    Icons.shopping_bag_rounded: 'purchases',
    Icons.auto_awesome_rounded: 'cosmetics',
    Icons.shield_rounded: 'moderation',
    Icons.badge_outlined: 'info',
    Icons.description_rounded: 'cvs',
    Icons.verified_user_outlined: 'kyc',
    Icons.phone_iphone_rounded: 'my_phone',
    Icons.phone_locked_rounded: 'phone_lock',
    Icons.password_rounded: 'password',
    Icons.my_location_rounded: 'live_location',
    Icons.palette_outlined: 'theme',
    Icons.music_note_rounded: 'music',
    Icons.support_agent_rounded: 'support',
    Icons.logout_rounded: 'logout',
    Icons.sms_outlined: 'sms',
    Icons.confirmation_number_rounded: 'ticket',
    Icons.description_outlined: 'terms',
    Icons.call_rounded: 'call',
    Icons.visibility_off_rounded: 'hidden',
    Icons.notifications_rounded: 'bell',
    Icons.monetization_on_rounded: 'coins',
    Icons.account_circle_rounded: 'avatar',
  };
}
